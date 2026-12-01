# Data safety form – answers

Play Console → Policy → App content → Data safety. These are the answers from 1.3.0 on (the first
release with the owner console's backend): statistics asked first, push announcements opt-in.

## Overview questions

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (Firebase uses HTTPS/TLS) |
| Do you provide a way for users to request that their data is deleted? | **Yes**. In the app: Settings → Anonymous install statistics off deletes the install record, the feedback and the identifier. Deletion URL: https://scroll-less-chandra.web.app/privacy |
| Does your app comply with Google Play Families policy? | Not targeting children |

## Data types

| Category | Data type | Collected? | Shared? | Ephemeral? | Required or optional | Purposes |
| --- | --- | --- | --- | --- | --- | --- |
| App info and performance | **Crash logs** | Yes | No | No | Required | App functionality |
| App info and performance | **Diagnostics** | Yes | No | No | Required | App functionality |
| Device or other IDs | **Device or other IDs** (Crashlytics installation ID; the random Firebase anonymous id; **(push)** the Firebase installation ID / messaging token) | Yes | No | No | **Optional** for the anonymous id and messaging; Crashlytics' id is required. Play has one row: answer **Required** | App functionality, Analytics, **(push)** Developer communications |
| App activity | **App interactions** (the days the app was first and last opened, per anonymous install) | Yes | No | No | **Optional** (asked first, off switch in Settings) | Analytics |
| App activity | **Other user-generated content** (feedback text the user typed and sent) | Yes | No | No | **Optional** | App functionality, Developer communications |

Everything else is **not collected**: location, personal info, financial info, health and fitness,
messages, photos and videos, audio, files and docs, calendar, contacts, web browsing, **installed apps**,
in-app search history, other actions.

Two things worth being exact about in the form:

- **"Installed apps" and "App activity" in other apps are not collected.** ScrollLess sees Instagram
  and YouTube through the Accessibility API, but what it counts never leaves the device; Play's
  definition of "collected" is data transmitted off the device. The install record holds the ScrollLess
  version, build, phone language and an announcements flag, and the server refuses any other field.
- **App version, build and phone language** have no data type of their own in the form. They travel
  with the rows above and are described in the privacy policy.

Service providers (Firebase / Google Cloud) process the data on the developer's behalf, which Play
treats as "not shared".

## The hidden developer sign-in

The owner console signs in with Google. It is hidden (seven taps on the version line) and meant for
the developer only, but nothing stops a curious user from finding it and signing in, at which point
Firebase Authentication holds their **email address** and Google account id until they tap "Sign out"
(the app then deletes that account). Play has no category for a developer-only sign-in, so it is
declared, which is the conservative answer:

| Category | Data type | Collected? | Shared? | Required or optional | Purposes |
| --- | --- | --- | --- | --- | --- |
| Personal info | **Email address** | Yes | No | Optional | Account management |
| Personal info | **User IDs** | Yes | No | Optional | Account management |

Under "account creation", the answer is that the app does **not** let users create an account (it has
none for users). The privacy policy describes the sign-in.

## Security practices

| Practice | Answer |
| --- | --- |
| Data is encrypted in transit | Yes |
| You can request that data be deleted | Yes |
| Committed to follow the Play Families policy | No (not a children's app) |
| Independent security review | No |
