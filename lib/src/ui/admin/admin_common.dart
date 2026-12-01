import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final _stamp = DateFormat('d MMM, HH:mm');
String stamp(DateTime? t) => t == null ? '' : _stamp.format(t);

/// Loads one thing for a console tab: a spinner, then the content, or the error with "Try again".
/// Pull down (or call [AdminLoaderState.reload]) to load again.
class AdminLoader<T> extends StatefulWidget {
  const AdminLoader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<AdminLoader<T>> createState() => AdminLoaderState<T>();
}

class AdminLoaderState<T> extends State<AdminLoader<T>> with AutomaticKeepAliveClientMixin {
  late Future<T> _future = widget.load();

  @override
  bool get wantKeepAlive => true;

  Future<void> reload() async {
    final next = widget.load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: reload, child: const Text('Try again')),
                ],
              ),
            ),
          );
        }
        return RefreshIndicator(onRefresh: reload, child: widget.builder(context, snap.data as T, reload));
      },
    );
  }
}

/// Runs an owner action and reports a failure in a snack bar. Returns whether it worked.
Future<bool> adminAction(BuildContext context, Future<void> Function() run, {String? done}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await run();
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
    return false;
  }
}
