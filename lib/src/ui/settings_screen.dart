import 'package:flutter/material.dart';

import '../app/app_controller.dart';
import '../app/cloud_controller.dart';
import '../cloud/cloud_backend.dart';
import '../cloud/cloud_models.dart';
import 'accessibility_disclosure.dart';
import 'admin/admin_screen.dart';
import 'cloud_cards.dart';
import 'feedback_screen.dart';
import 'home_screen.dart' show openSetup;
import 'privacy_screen.dart';
import 'setup_screen.dart' show showGoalDialog;
import 'widgets.dart';

String _fmtSeconds(int ms) => ms % 1000 == 0 ? '${ms ~/ 1000} s' : '${(ms / 1000).toStringAsFixed(1)} s';

const _watchChoices = [1000, 2000, 3000, 5000];

Future<void> _pickMinWatch(BuildContext context, AppController c) async {
  final picked = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Count a video after'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Text(
            'A Reel or Short only counts once it has stayed on screen this long. Swiping past faster is treated as not watched.',
            style: Theme.of(ctx).textTheme.bodySmall,
          ),
        ),
        for (final ms in _watchChoices)
          ListTile(
            leading: Icon(ms == c.minWatchMs ? Icons.radio_button_checked : Icons.radio_button_off,
                color: ms == c.minWatchMs ? Theme.of(ctx).colorScheme.primary : null),
            title: Text(_fmtSeconds(ms)),
            subtitle: Text(switch (ms) {
              1000 => 'Counts almost everything',
              2000 => 'Recommended',
              3000 => 'Stricter',
              _ => 'Only videos you really watched',
            }),
            onTap: () => Navigator.pop(ctx, ms),
          ),
      ],
    ),
  );
  if (picked != null) await c.setMinWatchMs(picked);
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller, required this.appVersion, this.cloud, this.admin});
  final AppController controller;
  final String appVersion;

  /// The optional backend; without it the screen is what it was before the backend existed.
  final CloudController? cloud;

  /// The owner console, opened by tapping the version line seven times.
  final AdminBackend? admin;

  Future<void> _confirm(BuildContext context, String title, String body, Future<void> Function() action, {String confirmLabel = 'Continue'}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok == true) await action();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final scheme = Theme.of(context).colorScheme;
        final enabled = c.accessibilityEnabled;
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              SectionTitle('Tracking'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.accessibility_new_rounded, color: enabled == true ? scheme.primary : scheme.error),
                      title: const Text('Accessibility service'),
                      subtitle: Text(enabled == null ? 'Checking…' : (enabled ? 'On · counting Reels and Shorts' : 'Off · counting is paused')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showAccessibilityDisclosure(context, c),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.widgets_rounded),
                      title: const Text('Home-screen widget'),
                      subtitle: Text(c.widgetAdded ? 'Added' : 'Not added yet'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openSetup(context, c),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.flag_rounded),
                      title: const Text('Daily goal'),
                      subtitle: Text(c.dailyGoal > 0 ? '${c.dailyGoal} short videos a day' : 'No goal set'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showGoalDialog(context, c),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: const Text('Count a video after'),
                      subtitle: Text('${_fmtSeconds(c.minWatchMs)} on screen · faster swipes are ignored'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _pickMinWatch(context, c),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    SwitchListTile(
                      secondary: const Icon(Icons.picture_in_picture_alt_outlined),
                      title: const Text('Floating counter'),
                      subtitle: const Text('Show today\'s count and time over Instagram and YouTube'),
                      value: c.overlayEnabled,
                      onChanged: c.setOverlayEnabled,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SectionTitle('Your data'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.restart_alt_rounded),
                      title: const Text('Reset today'),
                      subtitle: const Text('Clear today\'s counts and times; other days are kept'),
                      onTap: () => _confirm(context, 'Reset today?', 'Today\'s counts and times will be deleted. Other days are kept.', c.resetToday, confirmLabel: 'Reset'),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    ListTile(
                      leading: Icon(Icons.delete_forever_rounded, color: scheme.error),
                      title: Text('Delete all data', style: TextStyle(color: scheme.error)),
                      subtitle: const Text('Remove every count, time and detection from this phone'),
                      onTap: () => _confirm(context, 'Delete all data?', 'Every count, time and detection stored on this device will be removed. This cannot be undone.', c.clearAllData, confirmLabel: 'Delete'),
                    ),
                  ],
                ),
              ),
              if (cloud != null) ...[
                const SizedBox(height: 24),
                SectionTitle('Developer'),
                _CloudSection(cloud: cloud!),
              ],
              const SizedBox(height: 24),
              SectionTitle('Privacy & about'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: const Text('Privacy policy'),
                      subtitle: const Text('Your counts and history stay on your phone'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen())),
                    ),
                    const Divider(indent: 16, endIndent: 16),
                    _VersionTile(appVersion: appVersion, admin: admin, info: cloud?.info ?? AppInfo(version: appVersion, build: 0)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Feedback, the anonymous install record and announcements: everything that talks to the backend.
class _CloudSection extends StatelessWidget {
  const _CloudSection({required this.cloud});
  final CloudController cloud;

  Future<void> _announcements(BuildContext context, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final now = await cloud.setAnnouncements(on);
    if (on && !now) {
      messenger.showSnackBar(const SnackBar(content: Text('Announcements stay off: notifications are not allowed, or there is no connection.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => Card(
        child: Column(
          children: [
            ListTile(
              key: const Key('send-feedback'),
              leading: const Icon(Icons.rate_review_outlined),
              title: const Text('Send feedback'),
              subtitle: const Text('An idea, a problem, or what you like'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeedbackScreen(cloud: cloud))),
            ),
            const Divider(indent: 16, endIndent: 16),
            SwitchListTile(
              key: const Key('share-stats'),
              secondary: const Icon(Icons.insights_rounded),
              title: const Text('Anonymous install statistics'),
              subtitle: const Text('$installStatsSummary Turning it off deletes what was sent.'),
              isThreeLine: true,
              value: cloud.shareStats == true,
              onChanged: cloud.setShareStats,
            ),
            const Divider(indent: 16, endIndent: 16),
            SwitchListTile(
              key: const Key('announcements'),
              secondary: const Icon(Icons.campaign_outlined),
              title: const Text('Announcements'),
              subtitle: const Text('A rare notification from the developer, for example when an Instagram or YouTube update needs a new version'),
              isThreeLine: true,
              value: cloud.announcements,
              onChanged: (on) => _announcements(context, on),
            ),
          ],
        ),
      ),
    );
  }
}

/// The version line. Seven quick taps open the owner console; that it is hidden is a convenience,
/// not the lock (see AdminScreen).
class _VersionTile extends StatefulWidget {
  const _VersionTile({required this.appVersion, required this.admin, required this.info});
  final String appVersion;
  final AdminBackend? admin;
  final AppInfo info;

  @override
  State<_VersionTile> createState() => _VersionTileState();
}

class _VersionTileState extends State<_VersionTile> {
  static const _taps = 7;
  int _count = 0;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  void _tap() {
    final admin = widget.admin;
    if (admin == null) return;
    final now = DateTime.now();
    _count = now.difference(_last) > const Duration(seconds: 2) ? 1 : _count + 1;
    _last = now;
    if (_count < _taps) return;
    _count = 0;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AdminScreen(backend: admin, info: widget.info)));
  }

  @override
  Widget build(BuildContext context) => ListTile(
        key: const Key('version-tile'),
        leading: const Icon(Icons.info_outline_rounded),
        title: const Text('Version'),
        subtitle: Text(widget.appVersion),
        onTap: _tap,
      );
}
