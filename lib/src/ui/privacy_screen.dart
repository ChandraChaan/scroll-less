import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Public privacy policy URL (also linked from the Play listing).
const privacyPolicyUrl = 'https://scroll-less-chandra.web.app/privacy';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text('ScrollLess is built to keep your activity on your phone. Your counts, times and history never leave it.', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          _h(theme, 'What the app accesses'),
          _p(theme,
              'ScrollLess uses Android\'s Accessibility API to observe the Instagram and YouTube screens. It uses this to detect when a new Reel or Short is shown and to measure how long those screens are visible. For every other app it only receives the package name of the window that came to the front, so it can stop the timers; their content is never read.'),
          _h(theme, 'What is stored'),
          _p(theme,
              'Per-day counts and durations for Instagram and YouTube, plus one row per counted video containing a timestamp and a short hash derived from the words on screen. The words themselves are never stored. All of this lives in a local SQLite database inside the app\'s private storage and can be deleted at any time from Settings. The home-screen widget and your daily goal read the same local data.'),
          _h(theme, 'What leaves the device'),
          _p(theme,
              'Never your counts, your times, which apps you use, or anything read from the screen. What can leave:'),
          _p(theme,
              '• Crash reports, sent to Firebase Crashlytics: a stack trace, device model, OS version, app version and an installation identifier.'),
          _p(theme,
              '• An anonymous install record, only if you agreed to share it: the app version and build, your phone\'s language, whether announcements are on, and the first and last day the app was opened, under a random id created by Firebase. You are asked once and can turn it off in Settings; turning it off deletes the record and the id.'),
          _p(theme,
              '• Feedback, only when you send it from Settings: the words you typed, with the app version and phone language, under the same kind of random id.'),
          _p(theme,
              '• Announcements, only if you turn them on in Settings: your phone registers with Firebase Cloud Messaging to receive them. Turning them off removes the registration.'),
          _p(theme,
              'The app also reads one settings document from Firebase when it opens (whether an update is needed, and any notice from the developer). ScrollLess has no user accounts, no advertising and no tracking of what you do in the app.'),
          _h(theme, 'Permissions'),
          _p(theme,
              'Accessibility service: required to count videos and track time. Internet: crash reports and the items above. Notifications: asked only if you turn announcements on. ScrollLess does not request location, contacts, storage, camera or microphone permissions.'),
          _h(theme, 'Children'),
          _p(theme, 'ScrollLess is not directed at children under 13 and does not ask for or store your name, email or any account.'),
          _h(theme, 'Changes and contact'),
          _p(theme, 'Updates to this policy are published at the address below and in the app. Questions: open an issue on the project\'s GitHub repository or email the developer address shown on the Play Store listing.'),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse(privacyPolicyUrl), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open the online version'),
          ),
        ],
      ),
    );
  }

  Widget _h(ThemeData t, String s) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(s, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _p(ThemeData t, String s) => Text(s, style: t.textTheme.bodyMedium?.copyWith(height: 1.45));
}
