import 'package:flutter/material.dart';

import '../../cloud/admin_stats.dart';
import '../../cloud/cloud_backend.dart';
import '../../cloud/cloud_models.dart';
import '../../theme/app_theme.dart';
import '../widgets.dart';
import 'admin_common.dart';

/// Installs, new and active, by version and language. Counts of installs only: an install record
/// holds nothing about what its user watches.
class AdminOverviewTab extends StatelessWidget {
  const AdminOverviewTab({super.key, required this.backend, this.clock = DateTime.now});
  final AdminBackend backend;
  final DateTime Function() clock;

  @override
  Widget build(BuildContext context) {
    return AdminLoader<List<InstallRow>>(
      load: backend.installs,
      builder: (context, rows, _) {
        final s = AdminStats.from(rows, clock());
        final theme = Theme.of(context);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Tile('Installs sharing', '${s.installs}', key: const Key('stat-installs')),
                _Tile('New today', '${s.newToday}'),
                _Tile('New, 7 days', '${s.new7}'),
                _Tile('New, 30 days', '${s.new30}'),
                _Tile('Active today', '${s.activeToday}', key: const Key('stat-active-today')),
                _Tile('Active, 7 days', '${s.active7}'),
                _Tile('Active, 30 days', '${s.active30}'),
                _Tile('Came back', '${(s.cameBackShare * 100).round()}%'),
                _Tile('Announcements on', '${s.announcements}'),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Only installs whose user agreed to share are counted, so Google Play\'s install numbers are higher.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            SectionTitle('New installs, last 14 days'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
                child: _Bars(days: s.days),
              ),
            ),
            const SizedBox(height: 24),
            SectionTitle('App version'),
            _Split(entries: s.versions, total: s.installs),
            const SizedBox(height: 24),
            SectionTitle('Phone language'),
            _Split(entries: s.languages, total: s.installs),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 108,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(label, style: theme.textTheme.labelSmall, maxLines: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.days});
  final List<DayCount> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peak = days.fold<int>(1, (m, d) => d.installed > m ? d.installed : m);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in days)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(d.installed == 0 ? '' : '${d.installed}', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 2),
                  Container(
                    height: 4 + 72 * d.installed / peak,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: d.installed == 0 ? theme.colorScheme.outlineVariant : Brand.indigo,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${d.day.day}', style: theme.textTheme.labelSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Split extends StatelessWidget {
  const _Split({required this.entries, required this.total});
  final List<MapEntry<String, int>> entries;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (entries.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Nothing yet.')));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          children: [
            for (final e in entries.take(12))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(width: 76, child: Text(e.key, style: theme.textTheme.bodyMedium, overflow: TextOverflow.ellipsis)),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: total == 0 ? 0 : e.value / total, minHeight: 8),
                      ),
                    ),
                    SizedBox(width: 44, child: Text('${e.value}', textAlign: TextAlign.end, style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
