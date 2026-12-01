import 'package:flutter/material.dart';

import '../../cloud/cloud_backend.dart';
import '../../cloud/cloud_models.dart';
import 'admin_common.dart';

/// What users wrote from Settings → Send feedback: new, replied, fixed, with a note per item.
class AdminFeedbackTab extends StatefulWidget {
  const AdminFeedbackTab({super.key, required this.backend});
  final AdminBackend backend;

  @override
  State<AdminFeedbackTab> createState() => _AdminFeedbackTabState();
}

class _AdminFeedbackTabState extends State<AdminFeedbackTab> {
  String _filter = 'new';

  Future<void> _file(FeedbackItem item, Future<void> Function() reload) async {
    final result = await showDialog<({String status, String note})>(context: context, builder: (_) => _FileDialog(item: item));
    if (result == null || !mounted) return;
    if (await adminAction(context, () => widget.backend.fileFeedback(item.id, status: result.status, note: result.note))) await reload();
  }

  Future<void> _delete(FeedbackItem item, Future<void> Function() reload) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this feedback?'),
        content: const Text('It is removed for good.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await adminAction(context, () => widget.backend.deleteFeedback(item.id))) await reload();
  }

  @override
  Widget build(BuildContext context) {
    return AdminLoader<List<FeedbackItem>>(
      load: widget.backend.feedback,
      builder: (context, all, reload) {
        final theme = Theme.of(context);
        final shown = _filter == 'all' ? all : all.where((f) => f.status == _filter).toList();
        int count(String s) => all.where((f) => f.status == s).length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final s in [...feedbackStatuses, 'all'])
                  ChoiceChip(
                    label: Text(s == 'all' ? 'All ${all.length}' : '${s[0].toUpperCase()}${s.substring(1)} ${count(s)}'),
                    selected: _filter == s,
                    onSelected: (_) => setState(() => _filter = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing here.'))),
            for (final f in shown)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [f.kind.label, stamp(f.at), if (f.version.isNotEmpty) 'v${f.version}', f.language].where((p) => p.isNotEmpty).join(' · '),
                        style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(f.text, style: theme.textTheme.bodyMedium?.copyWith(height: 1.4)),
                      if (f.note.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('Note: ${f.note}', style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(onPressed: () => _delete(f, reload), child: const Text('Delete')),
                          TextButton(key: Key('file-${f.id}'), onPressed: () => _file(f, reload), child: Text(f.open ? 'File' : 'Change')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Its own widget so the text controller lives exactly as long as the dialog.
class _FileDialog extends StatefulWidget {
  const _FileDialog({required this.item});
  final FeedbackItem item;

  @override
  State<_FileDialog> createState() => _FileDialogState();
}

class _FileDialogState extends State<_FileDialog> {
  late final _note = TextEditingController(text: widget.item.note);
  late String _status = widget.item.open ? 'fixed' : widget.item.status;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('File feedback'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
            segments: [for (final s in feedbackStatuses) ButtonSegment(value: s, label: Text(s))],
            selected: {_status},
            onSelectionChanged: (s) => setState(() => _status = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('file-note'),
            controller: _note,
            maxLength: 1000,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'Note (only you see it)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('file-save'),
          onPressed: () => Navigator.pop(context, (status: _status, note: _note.text.trim())),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
