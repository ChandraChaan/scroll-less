import 'package:flutter/material.dart';

import '../../cloud/cloud_backend.dart';
import '../../cloud/cloud_models.dart';
import '../widgets.dart';
import 'admin_common.dart';

/// Push announcements through the admin-only sendPush function: test on this phone, check the
/// reach without sending, then send to every install that turned announcements on.
class AdminSendTab extends StatefulWidget {
  const AdminSendTab({super.key, required this.backend});
  final AdminBackend backend;

  @override
  State<AdminSendTab> createState() => _AdminSendTabState();
}

class _AdminSendTabState extends State<AdminSendTab> with AutomaticKeepAliveClientMixin {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _link = TextEditingController();
  final _history = GlobalKey<AdminLoaderState<List<Campaign>>>();
  bool _force = false;
  bool _busy = false;
  String? _status;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _link.dispose();
    super.dispose();
  }

  PushRequest _request({bool test = false}) =>
      PushRequest(title: _title.text.trim(), body: _body.text.trim(), link: _link.text.trim(), test: test, force: _force);

  String? _problem() {
    if (_title.text.trim().isEmpty) return 'Write a title.';
    if (_body.text.trim().isEmpty) return 'Write a message.';
    final link = _link.text.trim();
    if (link.isNotEmpty && !link.startsWith('https://')) return 'The link must start with https://';
    return null;
  }

  Future<void> _run(Future<String> Function() action) async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _status = problem);
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    String status;
    try {
      status = await action();
    } catch (e) {
      status = '$e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = status;
      });
    }
  }

  Future<void> _send() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _status = problem);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send to everyone?'),
        content: Text('"${_title.text.trim()}" goes to every install with announcements on. It cannot be taken back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(key: const Key('send-confirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      final reach = await widget.backend.sendPush(_request());
      await _history.currentState?.reload();
      return 'Sent. About $reach installs have announcements on.';
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        TextField(key: const Key('push-title'), controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(
          key: const Key('push-body'),
          controller: _body,
          maxLength: 400,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Message', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('push-link'),
          controller: _link,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Link opened on tap (optional, https://)', border: OutlineInputBorder()),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Send anyway in quiet hours'),
          subtitle: const Text('Broadcasts are refused 9 PM to 6 AM India time'),
          value: _force,
          onChanged: (v) => setState(() => _force = v ?? false),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton(
              key: const Key('push-test'),
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await widget.backend.sendPush(_request(test: true));
                        return 'Test sent to this phone. The first one can take a minute to arrive.';
                      }),
              child: const Text('Test on this phone'),
            ),
            OutlinedButton(
              key: const Key('push-reach'),
              onPressed: _busy
                  ? null
                  : () => _run(() async => 'Nothing was sent. ${await widget.backend.pushReach(_request())} installs have announcements on.'),
              child: const Text('Check reach'),
            ),
            FilledButton(key: const Key('push-send'), onPressed: _busy ? null : _send, child: const Text('Send to everyone')),
          ],
        ),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
        if (_status != null) ...[
          const SizedBox(height: 12),
          Text(_status!, key: const Key('push-status'), style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: 8),
        Text(
          'Only people who turned on Announcements in Settings get a notification. To reach everyone, use the in-app notice on the App tab instead.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        SectionTitle('Sent'),
        SizedBox(
          height: 320,
          child: AdminLoader<List<Campaign>>(
            key: _history,
            load: widget.backend.campaigns,
            builder: (context, sent, _) => ListView(
              children: [
                if (sent.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Nothing sent yet.')),
                for (final c in sent)
                  Card(
                    child: ListTile(
                      title: Text(c.title),
                      subtitle: Text([stamp(c.at), c.audience == 'test' ? 'test' : 'reach ${c.reach}', c.status].where((p) => p.isNotEmpty).join(' · ')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
