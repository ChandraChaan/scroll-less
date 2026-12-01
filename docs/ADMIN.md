# Owner console, install statistics, feedback and announcements

Modelled on Devalay's admin screen (Google sign-in, access decided by Firebase, never by the app),
cut down to what suits an app whose promise is that your scrolling stays on your phone.

**State of this work (2 Dec 2026):** the code ships in 1.3.0 (build 6). On the Firebase project
(`scroll-less-chandra`) Authentication (Anonymous and Google) and Firestore are on and the rules are
deployed. Not done: the admin grant, and the `sendPush` function (needs the Blaze plan), so the Send
tab cannot send yet. See [Setting it up](#setting-it-up).

## The line that is never crossed

What ScrollLess counts (Reels, Shorts, times, which app was open, the per-video hashes) stays in the
SQLite database on the phone. `CloudController` (the only code that talks to the backend) has no access
to that database, the install record has four fixed fields, and `firestore.rules` refuses any other
field, so a future change cannot start uploading usage without also changing the rules and failing
`functions/test/rules.test.js` and `test/backend_contract_test.dart`.

## What the app sends

| Where | What | When |
|---|---|---|
| Firestore `installs/{id}` | `firstSeen`, `lastSeen` (server times), `v` app version, `build`, `lang` phone language (`en`, `hi`…), `np` announcements on/off | **Only after the user tapped "Share"** on the one-time card on the Today tab (or turned the switch on in Settings). At most one write a day, plus one when a field changes. |
| Firestore `feedback/{auto}` | `uid`, `at`, `kind` (idea / problem / praise), `text` ≤ 2000, `v`, `build`, `lang`, `done` | When the user sends feedback from Settings |
| Firebase Cloud Messaging | A registration for the topic `announcements` (no token is stored in Firestore) | Only if the user turns on Settings → Announcements, which also asks for the notification permission |
| Firestore `config/app` (read only) | Nothing is uploaded; the app reads `minBuild`, `latestBuild`, `notice` | On every app start, and on return to the foreground when the last read is over an hour old, with or without the above |

`{id}` / `uid` is a Firebase **anonymous** account created the first time one of the first two rows
needs it: a random id, no name, no email. Settings → **Anonymous install statistics** off deletes the
install record, the feedback that install sent, and the anonymous account itself. Turning announcements
off unsubscribes and unregisters the phone from FCM (`firebase_messaging_auto_init_enabled` is `false`
in the manifest, so nothing registers before the user opts in).

Code: `lib/src/app/cloud_controller.dart`, `lib/src/cloud/` (`cloud_backend.dart` is the interface the
tests fake, `firebase_backend.dart` the real thing), `lib/src/ui/cloud_cards.dart`,
`lib/src/ui/feedback_screen.dart`.

## The console

Settings → tap the **Version** line 7 times → sign in with Google
(`lib/src/ui/admin/`).

- **Overview** (numbers from `lib/src/cloud/admin_stats.dart`, unit-tested): installs sharing
  statistics, new today / 7 d / 30 d, active today / 7 d / 30 d, share that came back on a later day,
  installs with announcements on, new installs for the last 14 days, split by app version and by phone
  language. It counts only installs whose user agreed, so it is lower than Play Console's installs;
  use it for version adoption and activity, and Play Console for totals. Reads up to 5000 install
  records per open.
- **Feedback:** new / replied / fixed, a private note per item, delete.
- **Send:** a push announcement: *Test on this phone*, *Check reach* (dry run, nothing sent), *Send to
  everyone* (with a confirmation). Broadcasts are refused 9 PM–6 AM India time unless "Send anyway" is
  ticked. It reaches only installs that turned announcements on.
- **App:** remote settings. *Newest build on Google Play* (older builds get an "update available"
  card), *Oldest build allowed* (builds below it see only "Please update ScrollLess"; the console asks
  before raising it, and says so when it would lock the phone in your hand), and one **in-app notice**
  (title, text, optional https link) shown on the Today tab of every install until dismissed. The notice
  needs no permission and no opt-in, so it is the way to reach everybody.

A forced update only replaces the Flutter screens. The accessibility service, the floating counter and
the widgets are native and keep working. The last settings read are cached, so flight mode does not
skip a forced update; if `minBuild` is ever set wrongly, lower it in the console or directly in the
Firebase console (`config/app`) and installs unlock the next time they open.

### Who is an admin

The hidden entry is a convenience, not the lock. `firestore.rules` (`isAdmin()`) and the `sendPush`
function allow the console's reads and writes only when the signed-in account has the custom claim
`admin: true`, **or** a document `admins/{uid}` exists. Neither can be written by any app
(`allow write: if false`). Anybody else who finds the entry and signs in sees "not an admin" and their
account id; "Sign out" there also deletes that Google account from the project, because ScrollLess has
no user accounts.

The console signs in on a second Firebase app instance (`owner`), so your Google account never
replaces your phone's anonymous install id.

To grant:

1. Open the console on your phone and sign in with Google. It shows "not an admin" and the account id.
   Leave that page open (signing out would delete the account again).
2. Either run the script, or add the Firestore document `admins/<that id>` (any field) in the console:

   ```bash
   gcloud auth application-default login          # once, as the owner of scroll-less-chandra
   cd tools/admin && npm install
   node set-admin-claim.mjs --email you@gmail.com            # grant
   node set-admin-claim.mjs --email you@gmail.com --show     # check
   node set-admin-claim.mjs --email you@gmail.com --revoke   # revoke
   ```

3. Tap **Check again**.

## Setting it up

All of this is the owner's to do or approve. **Done on 2 Dec 2026:** steps 1 to 5 (Anonymous and
Google sign-in, Firestore in `asia-south1`, the upload and Play app-signing fingerprints,
`google-services.json`, rules and indexes deployed). Still open: 6 (admin grant), 7 (push) and 8.
`firebase.json` pins the Firestore location, because the CLI otherwise creates a missing database
in the US (`nam5`).

1. **Firebase console → Authentication → Sign-in method:** enable **Anonymous** and **Google**.
2. **Firestore Database → Create database**, production mode. Suggested location `asia-south1`
   (Mumbai), the same region the function uses. The location cannot be changed later.
3. **Project settings → Your apps → Android:** add the SHA-1 of every key the app is signed with.
   The upload key is already there (`362A35…DC76`). Add the **Play app signing** key (Play Console →
   Test and release → App integrity → App signing) or Google sign-in fails with a
   `clientConfigurationError` in builds installed from Play, and the debug key if you want to try the
   console in a debug build.
4. Download **google-services.json** again and replace `android/app/google-services.json`: it now
   contains the web client id Google sign-in needs. (Alternatively build with
   `--dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id>`.)
5. Deploy the rules, **before** any build with this code reaches users:

   ```bash
   firebase deploy --only firestore:rules,firestore:indexes --project scroll-less-chandra
   ```

6. Grant yourself admin (above), then open **App** in the console and save the current build numbers.
7. Push announcements only: move the project to the **Blaze** plan (Cloud Functions need it; at this
   scale the cost is a few rupees a month at most), then

   ```bash
   cd functions && npm install && cd ..
   firebase deploy --only functions --project scroll-less-chandra
   ```

   Without this step everything else works and the Send tab says the function is not deployed.
8. Publish the new privacy policy (`store/hosting/privacy.html`), Data safety answers and listing
   text (`store/listing/`) and release a build.

**Careful:** `firebase.json` now lists Firestore and Functions next to Hosting, so a bare
`firebase deploy` deploys all three. To update only the privacy page use
`firebase deploy --only hosting`.

## Before a release that contains this

The published policy, the Play listing, the Data safety form and the README all say that nothing but
crash reports leaves the phone and that there is no notification permission. Those statements become
untrue the moment this code ships, so, in this order:

1. Decide the open points in [Decisions for the owner](#decisions-for-the-owner).
2. Check the effective date in `store/hosting/privacy.html` and `firebase deploy --only hosting`.
3. Update Play Console → Data safety from `store/listing/data_safety.md`, and the listing and the
   permissions declaration from `store/listing/listing.md` and `store/listing/permissions_declaration.md`.
4. Deploy the rules (step 5 above).
5. Bump the version and release.

## Tests

```bash
flutter analyze && flutter test                  # app, console, controller, stats, contract checks
cd functions && npm install && npm test          # sendPush validation, quiet hours, message shape
# Security rules, on the local emulator (needs Java 21+; nothing touches the real project):
firebase emulators:exec --only firestore --project demo-scroll-less "npm --prefix functions run test:rules"
```

`test/backend_contract_test.dart` reads `firestore.rules` and `functions/lib.js` and fails when the
fields the app writes, the topics, the region or the notification channel drift apart.
`.github/workflows/ci.yml` runs all three on every pull request.

Checked on the live project (2 Dec 2026, Pixel 7 emulator): "Share" created an anonymous account and
an install record, and turning statistics off removed both. Not verified yet: Google sign-in on a real
phone, feedback, and a real push arriving (the function is not deployed).

## Limits

- Spark plan: 50k Firestore reads and 20k writes a day. Each sharing install costs one read and one
  write a day, plus one read of `config/app` per app start (and at most one an hour while it stays in memory) for every install. The Overview costs one
  read per install record each time it is opened or refreshed.
- No App Check. Anyone with the app's public Firebase config can create anonymous ids and write
  well-formed install records or feedback (the rules bound their shape and size, nothing else). If
  junk appears, add App Check with Play Integrity and enforce it on Firestore and the function.
- `installs` records are never expired automatically. An install that was uninstalled simply stops
  being "active".
- A push shows nothing while ScrollLess itself is open in the foreground (Android does not display
  notification messages for the foreground app); it is shown the usual way otherwise.
- The owner's phone joins the FCM topic `owner-test` for test sends. Topics are not access-controlled
  by Firebase, so treat a test message as public, like the broadcast it previews.

## Decisions for the owner

1. **Ship the backend at all?** It changes the app's pitch from "nothing but crash reports leaves the
   phone" to "nothing about your scrolling leaves the phone". The policy and listing texts are written for the second.
2. **Statistics: asked first (current) or on by default?** Now nothing is reported until the user taps
   "Share", which undercounts but matches the app's promise. On-by-default with the same off switch is
   a one-line change (`CloudController.shareStats`), and would need the policy wording changed.
3. **Push announcements?** They add the notification permission to the manifest (the published policy
   says the app requests none), need the Blaze plan, and reach only people who opt in. The in-app
   notice already reaches everyone. To drop push: remove `firebase_messaging`, the Announcements switch,
   the Send tab and `functions/`.
4. Enabling Authentication and Firestore, the Firestore location, deploying the rules, Blaze and the
   function, publishing the policy and Data safety changes, the version bump and the release.
5. Whether to declare the hidden developer sign-in in Data safety (see the note in
   `store/listing/data_safety.md`, which declares it).
