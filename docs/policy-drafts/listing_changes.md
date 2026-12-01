# Listing, declaration and README wording for the first release with the backend (draft)

These lines are true for 1.2.0 and stop being true once a build with the owner console's backend
ships. Nothing here has been changed in Play Console or in `store/listing/`.

## Play listing (`store/listing/listing.md`)

Section "PRIVATE BY DESIGN", replace the first and fourth bullets:

| Now | Proposed |
| --- | --- |
| • Everything is stored on your phone in a local database. There is no account, no sync, no analytics and no ads. | • Your counts, times and history are stored on your phone in a local database and are never uploaded. There is no account, no sync and no ads. |
| • The only data that leaves your device is an anonymous crash report if the app crashes. | • What can leave your device: an anonymous crash report if the app crashes, and, only if you choose, an anonymous "this install exists" record (app version and language), feedback you send, and a registration for announcements. |

Release notes, replace "• 100% on-device: no account, no analytics, no ads" with:

```
• Your counts stay on your phone: no account, no ads
• New: send feedback from Settings; optional announcements when an update is needed
```

(Both stay well inside Play's 4000 / 500 character limits.)

## Permissions declaration (`store/listing/permissions_declaration.md`)

Manifest permissions of the release APK built from this branch (`aapt2 dump permissions`):

| Permission | Why |
| --- | --- |
| `android.permission.INTERNET` | Crash reports; reading remote settings; and, only when the user chooses, the anonymous install record, feedback and announcements |
| `android.permission.POST_NOTIFICATIONS` | **New.** Runtime permission, requested only when the user turns on Settings → Announcements |
| `android.permission.ACCESS_NETWORK_STATE`, `WAKE_LOCK`, `com.google.android.c2dm.permission.RECEIVE` | Firebase SDKs (Crashlytics, Firestore, Cloud Messaging); no user-facing behaviour |
| `android.permission.USE_BIOMETRIC`, `USE_FINGERPRINT`, `com.google.android.providers.gsf.permission.READ_GSERVICES` | **New.** Declared by Google's sign-in libraries (Credential Manager, used only by the hidden developer sign-in); ScrollLess never shows a biometric prompt |
| `android.permission.BIND_ACCESSIBILITY_SERVICE` (on the service) | Unchanged |

The sentence "No runtime (dangerous) permissions are requested" becomes: "The only runtime permission
is notifications, requested when the user turns on announcements."

Accessibility API declaration: the answer to **"Is user data collected through the API transmitted
off-device?" stays "No"**. Nothing the accessibility service reads or counts is part of any upload, and
the security rules refuse such fields. It is worth saying so explicitly in the form now that the app
has a backend: "The app's optional backend receives only the app version, phone language and an
install date; no data obtained through the Accessibility API is transmitted."

## Publish checklist (`store/PUBLISH_CHECKLIST.md`)

- "permissions: INTERNET, ACCESS_NETWORK_STATE only" → the list above.
- Add: deploy `firestore.rules` and the new privacy policy **before** rollout (docs/ADMIN.md).
- APK size: the release APK from this branch is 56.6 MB (three ABIs); compare with the 1.2.0 APK before
  writing a number in the listing.
