import 'package:flutter/material.dart';

import '../app/app_controller.dart';
import '../app/cloud_controller.dart';
import '../cloud/cloud_backend.dart';
import '../cloud/cloud_models.dart';
import 'cloud_cards.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller, required this.appVersion, this.cloud, this.admin});
  final AppController controller;
  final String appVersion;

  /// The optional backend and the owner console behind it; both null in a build without them.
  final CloudController? cloud;
  final AdminBackend? admin;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cloud = widget.cloud;
    if (cloud == null) return _tabs();
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => cloud.update == UpdateStatus.required ? const UpdateRequiredScreen() : _tabs(),
    );
  }

  Widget _tabs() {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(controller: widget.controller, cloud: widget.cloud),
          HistoryScreen(controller: widget.controller),
          SettingsScreen(controller: widget.controller, appVersion: widget.appVersion, cloud: widget.cloud, admin: widget.admin),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today_rounded), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart_rounded), label: 'History'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
        ],
      ),
    );
  }
}
