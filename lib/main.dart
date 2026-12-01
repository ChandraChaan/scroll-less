import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'firebase_options.dart';
import 'src/app/app_controller.dart';
import 'src/app/cloud_controller.dart';
import 'src/cloud/cloud_backend.dart';
import 'src/cloud/cloud_models.dart';
import 'src/cloud/firebase_backend.dart';
import 'src/data/preferences.dart';
import 'src/data/stats_repository.dart';
import 'src/native/scrollless_platform.dart';
import 'src/theme/app_theme.dart';
import 'src/ui/app_shell.dart';
import 'src/ui/cloud_cards.dart' show openExternal;
import 'src/ui/onboarding_screen.dart';

const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.3.0');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Crashlytics only ever receives stack traces and is disabled for debug builds. The other
  // network-facing part is the optional backend behind CloudController (docs/ADMIN.md): remote
  // settings, feedback the user sends, and an anonymous install record once the user agreed.
  // Nothing the accessibility service counts is ever given to either.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  final preferences = SharedAppPreferences();
  final controller = AppController(
    platform: MethodChannelScrollLessPlatform(),
    repository: SqliteStatsRepository(),
    preferences: preferences,
  );
  final onboarded = await preferences.onboardingDone;
  final cloud = CloudController(
    backend: FirebaseCloudBackend(),
    preferences: preferences,
    info: await _appInfo(),
    openLink: openExternal,
  );

  runApp(ScrollLessApp(controller: controller, showOnboarding: !onboarded, cloud: cloud, admin: FirebaseAdminBackend()));
}

Future<AppInfo> _appInfo() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return AppInfo(version: info.version, build: int.tryParse(info.buildNumber) ?? 0);
  } catch (_) {
    return const AppInfo(version: appVersion, build: 0);
  }
}

class ScrollLessApp extends StatefulWidget {
  const ScrollLessApp({super.key, required this.controller, required this.showOnboarding, this.cloud, this.admin});
  final AppController controller;
  final bool showOnboarding;
  final CloudController? cloud;
  final AdminBackend? admin;

  @override
  State<ScrollLessApp> createState() => _ScrollLessAppState();
}

class _ScrollLessAppState extends State<ScrollLessApp> {
  late bool _onboarding = widget.showOnboarding;

  @override
  void initState() {
    super.initState();
    widget.controller.start();
    unawaited(widget.cloud?.start());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScrollLess',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: _onboarding
          ? OnboardingScreen(controller: widget.controller, onDone: () => setState(() => _onboarding = false))
          : AppShell(
              controller: widget.controller,
              appVersion: widget.cloud?.info.version ?? appVersion,
              cloud: widget.cloud,
              admin: widget.admin,
            ),
    );
  }
}
