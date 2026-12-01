import 'package:flutter/material.dart';

import '../../cloud/cloud_backend.dart';
import '../../cloud/cloud_models.dart';
import '../widgets.dart';
import 'admin_common.dart';

/// Remote settings: which builds must update, which may, and the one in-app notice. Every install
/// reads them when it opens.
class AdminAppTab extends StatelessWidget {
  const AdminAppTab({super.key, required this.backend, required this.info});
  final AdminBackend backend;
  final AppInfo info;

  @override
  Widget build(BuildContext context) {
    return AdminLoader<RemoteSettings>(
      load: backend.settings,
      builder: (context, settings, reload) => _Form(backend: backend, info: info, settings: settings, reload: reload),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({required this.backend, required this.info, required this.settings, required this.reload});
  final AdminBackend backend;
  final AppInfo info;
  final RemoteSettings settings;
  final Future<void> Function() reload;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final _min = TextEditingController(text: '${widget.settings.minBuild}');
  late final _latest = TextEditingController(text: '${widget.settings.latestBuild}');
  late final _title = TextEditingController(text: widget.settings.notice?.title ?? '');
  late final _body = TextEditingController(text: widget.settings.notice?.body ?? '');
  late final _link = TextEditingController(text: widget.settings.notice?.link ?? '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_min, _latest, _title, _body, _link]) {
      c.dispose();
    }
    super.dispose();
  }

  /// What the form holds, or a sentence about what is wrong with it.
  ({RemoteSettings? settings, String? error}) _read() {
    final min = int.tryParse(_min.text.trim()), latest = int.tryParse(_latest.text.trim());
    if (min == null || latest == null || min < 0 || latest < 0) return (settings: null, error: 'Build numbers are whole numbers, 0 or more.');
    final title = _title.text.trim(), body = _body.text.trim(), link = _link.text.trim();
    Notice? notice;
    if (title.isNotEmpty) {
      if (link.isNotEmpty && !link.startsWith('https://')) return (settings: null, error: 'The notice link must start with https://');
      final old = widget.settings.notice;
      // A notice with new words gets a new id, so people who dismissed the old one see it.
      final same = old != null && old.title == title && old.body == body && old.link == link;
      notice = Notice(id: same ? old.id : DateTime.now().millisecondsSinceEpoch.toRadixString(36), title: title, body: body, link: link);
    } else if (body.isNotEmpty) {
      return (settings: null, error: 'The notice needs a title (clear the text to remove the notice).');
    }
    final settings = RemoteSettings(minBuild: min, latestBuild: latest, notice: notice);
    return (settings: settings.problem() == null ? settings : null, error: settings.problem());
  }

  Future<void> _save() async {
    final read = _read();
    final settings = read.settings;
    if (settings == null) {
      setState(() => _error = read.error);
      return;
    }
    setState(() => _error = null);
    final locked = settings.minBuild - widget.settings.minBuild > 0;
    if (locked) {
      final own = widget.info.build > 0 && widget.info.build < settings.minBuild;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Force an update?'),
          content: Text(
            'Every install below build ${settings.minBuild} will see only "Please update" until it updates. '
            '${own ? 'That includes this phone (build ${widget.info.build}). ' : ''}'
            'Make sure build ${settings.minBuild} or newer is live on Google Play first.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(key: const Key('app-force-confirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Force update')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    final saved = await adminAction(context, () => widget.backend.saveSettings(settings), done: 'Saved. Installs pick it up the next time they open.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const border = OutlineInputBorder();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        SectionTitle('Updates'),
        Text('This phone runs ${widget.info.version} (build ${widget.info.build}).', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        TextField(
          key: const Key('app-latest'),
          controller: _latest,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Newest build on Google Play', helperText: 'Older builds see "A newer ScrollLess is out"', border: border),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('app-min'),
          controller: _min,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Oldest build allowed', helperText: 'Builds below this must update. 0 forces nobody.', border: border),
        ),
        const SizedBox(height: 24),
        SectionTitle('In-app notice'),
        Text('Shown as a card on the Today tab of every install until dismissed. Clear the title to remove it.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        TextField(key: const Key('app-notice-title'), controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'Title', border: border)),
        const SizedBox(height: 8),
        TextField(
          key: const Key('app-notice-body'),
          controller: _body,
          maxLength: 400,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Text', border: border),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('app-notice-link'),
          controller: _link,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Link (optional, https://)', border: border),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, key: const Key('app-error'), style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 16),
        FilledButton(key: const Key('app-save'), onPressed: _busy ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
