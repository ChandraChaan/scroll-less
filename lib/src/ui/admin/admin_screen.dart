import 'package:flutter/material.dart';

import '../../cloud/cloud_backend.dart';
import '../../cloud/cloud_models.dart';
import '../../theme/app_theme.dart';
import 'admin_app_tab.dart';
import 'admin_feedback_tab.dart';
import 'admin_overview_tab.dart';
import 'admin_send_tab.dart';

/// Owner console: how many installs there are, what people wrote, announcements and the remote
/// settings.
///
/// Opened by tapping the version in Settings seven times. Hiding the entry is a convenience, not
/// the control: every read and write behind this screen is allowed by the Firestore rules (and the
/// sendPush function) only for an account with the `admin` claim or an `admins/{uid}` record, which
/// no app can grant. An account that is not the owner's sees nothing but "not an admin".
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.backend, required this.info});
  final AdminBackend backend;
  final AppInfo info;

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late final Stream<AdminUser?> _user = widget.backend.user;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AdminUser?>(
      stream: _user,
      builder: (context, snap) {
        if (snap.hasError) return _Message(title: 'Owner console', text: 'Firebase is not available: ${snap.error}');
        if (snap.connectionState == ConnectionState.waiting) return const _Message(title: 'Owner console', busy: true);
        final user = snap.data;
        if (user == null) return _SignIn(backend: widget.backend);
        return _Gate(key: ValueKey(user.uid), backend: widget.backend, user: user, info: widget.info);
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, this.text = '', this.busy = false});
  final String title, text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: busy ? const CircularProgressIndicator() : Text(text, textAlign: TextAlign.center),
          ),
        ),
      );
}

class _SignIn extends StatefulWidget {
  const _SignIn({required this.backend});
  final AdminBackend backend;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backend.signIn();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Owner console')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.admin_panel_settings_rounded, size: 72, color: Brand.indigo),
              const SizedBox(height: 16),
              Text('For the developer', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text(
                'Sign in with the Google account that has admin access. There is nothing here for anyone else, and ScrollLess needs no account to work.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('admin-sign-in'),
                onPressed: _busy ? null : _signIn,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.login_rounded),
                label: const Text('Sign in with Google'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error), textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks Firebase whether this account is an admin. The answer only decides what to draw: an
/// account that is not an admin could not read anything even if this check were skipped.
class _Gate extends StatefulWidget {
  const _Gate({super.key, required this.backend, required this.user, required this.info});
  final AdminBackend backend;
  final AdminUser user;
  final AppInfo info;

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  late Future<bool> _isAdmin = widget.backend.isAdmin();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _isAdmin,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const _Message(title: 'Owner console', busy: true);
        if (snap.data == true) return _Dashboard(backend: widget.backend, user: widget.user, info: widget.info);
        return Scaffold(
          appBar: AppBar(title: const Text('Owner console')),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_rounded, size: 56),
                  const SizedBox(height: 12),
                  Text(
                    snap.hasError
                        ? 'Could not check access: ${snap.error}'
                        : '${widget.user.email.isEmpty ? 'This account' : widget.user.email} is not an admin.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  SelectableText('Account id: ${widget.user.uid}', textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    'Signing out also removes this account from ScrollLess.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    children: [
                      OutlinedButton(
                        key: const Key('admin-check-again'),
                        onPressed: () => setState(() {
                          _isAdmin = widget.backend.isAdmin();
                        }),
                        child: const Text('Check again'),
                      ),
                      FilledButton(
                        key: const Key('admin-sign-out'),
                        onPressed: () => widget.backend.signOut(forget: true),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.backend, required this.user, required this.info});
  final AdminBackend backend;
  final AdminUser user;
  final AppInfo info;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Owner console'),
          actions: [
            IconButton(
              key: const Key('admin-dashboard-sign-out'),
              tooltip: 'Sign out ${user.email}',
              onPressed: backend.signOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
          bottom: const TabBar(
            tabs: [Tab(text: 'Overview'), Tab(text: 'Feedback'), Tab(text: 'Send'), Tab(text: 'App')],
          ),
        ),
        body: TabBarView(
          children: [
            AdminOverviewTab(backend: backend),
            AdminFeedbackTab(backend: backend),
            AdminSendTab(backend: backend),
            AdminAppTab(backend: backend, info: info),
          ],
        ),
      ),
    );
  }
}
