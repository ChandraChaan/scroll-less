import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/cloud_controller.dart';
import '../cloud/cloud_models.dart';
import '../theme/app_theme.dart';

/// ScrollLess on Google Play.
const playStoreUrl = 'https://play.google.com/store/apps/details?id=dev.chandra.scroll_less';

/// What the anonymous install record holds, in the words every screen uses for it.
const installStatsSummary =
    'The app version, your phone\'s language and the day the app was last opened, under a random id. '
    'Never your counts, your times or which apps you use.';

Future<void> openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// The cards the backend can put above the Today hero: the one-time statistics question, the
/// owner's notice and "an update is available". Empty when there is nothing to say.
class CloudCards extends StatelessWidget {
  const CloudCards({super.key, required this.cloud});
  final CloudController cloud;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final notice = cloud.notice;
        return Column(
          children: [
            if (cloud.update == UpdateStatus.available) ...[
              const _UpdateAvailableCard(),
              const SizedBox(height: 14),
            ],
            if (notice != null) ...[
              _NoticeCard(notice: notice, onDismiss: cloud.dismissNotice),
              const SizedBox(height: 14),
            ],
            if (cloud.shareStats == null) ...[
              _StatsQuestionCard(onAnswer: cloud.setShareStats),
              const SizedBox(height: 14),
            ],
          ],
        );
      },
    );
  }
}

class _StatsQuestionCard extends StatelessWidget {
  const _StatsQuestionCard({required this.onAnswer});
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('stats-question'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.insights_rounded, color: Brand.indigo),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Help count installs?', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'ScrollLess can tell its developer that this install exists, so he knows how many people use each version. '
              '$installStatsSummary You can change this in Settings at any time.',
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(key: const Key('stats-no'), onPressed: () => onAnswer(false), child: const Text('No thanks')),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('stats-yes'),
                  onPressed: () => onAnswer(true),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  child: const Text('Share'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice, required this.onDismiss});
  final Notice notice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('notice-card'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_rounded, color: Brand.coral),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(notice.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            if (notice.body.isNotEmpty) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(notice.body, style: theme.textTheme.bodySmall?.copyWith(height: 1.4)),
              ),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (notice.link.isNotEmpty) TextButton(onPressed: () => openExternal(notice.link), child: const Text('Open')),
                TextButton(key: const Key('notice-dismiss'), onPressed: onDismiss, child: const Text('Got it')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateAvailableCard extends StatelessWidget {
  const _UpdateAvailableCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('update-available'),
      child: ListTile(
        leading: const Icon(Icons.system_update_rounded, color: Brand.mint),
        title: Text('A newer ScrollLess is out', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: const Text('Update to keep counting accurate'),
        trailing: FilledButton(
          onPressed: () => openExternal(playStoreUrl),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
          child: const Text('Update'),
        ),
      ),
    );
  }
}

/// Shown instead of the tabs when the owner retired this build. The accessibility service is not
/// touched: counting, the widget and the floating counter carry on.
class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.system_update_rounded, size: 64, color: Brand.indigo),
                const SizedBox(height: 16),
                Text('Please update ScrollLess', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Text(
                  'This version no longer counts reliably. Your history is safe on this phone and counting continues in the background; update to open the app again.',
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const Key('update-now'),
                  onPressed: () => openExternal(playStoreUrl),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Open Google Play'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
