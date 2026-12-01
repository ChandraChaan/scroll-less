import 'package:flutter/material.dart';

import '../app/cloud_controller.dart';
import '../cloud/cloud_models.dart';

/// Settings → Send feedback. The note goes to the developer with the app version and phone
/// language; nothing ScrollLess counted is attached.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.cloud});
  final CloudController cloud;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _text = TextEditingController();
  FeedbackKind _kind = FeedbackKind.idea;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'Write a few words first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final sent = await widget.cloud.sendFeedback(_kind, _text.text);
    if (!mounted) return;
    if (sent) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sent. Thank you!')));
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = 'Could not send it. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SegmentedButton<FeedbackKind>(
            segments: [for (final k in FeedbackKind.values) ButtonSegment(value: k, label: Text(k.label))],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('feedback-text'),
            controller: _text,
            minLines: 5,
            maxLines: 10,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'What should change, what went wrong, or what you like',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sent with the app version and your phone\'s language, under a random id. Your counts and history are never attached. Please do not include personal details.',
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('feedback-send'),
            onPressed: _busy ? null : _send,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send_rounded),
            label: const Text('Send'),
          ),
        ],
      ),
    );
  }
}
