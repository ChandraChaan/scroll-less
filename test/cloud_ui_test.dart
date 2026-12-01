import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/app/cloud_controller.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';
import 'package:scroll_less/src/data/preferences.dart';
import 'package:scroll_less/src/ui/app_shell.dart';
import 'package:scroll_less/src/ui/feedback_screen.dart';
import 'package:scroll_less/src/ui/home_screen.dart';
import 'package:scroll_less/src/ui/settings_screen.dart';

import 'app_test.dart' show makeController, reveal, settle, wrap;
import 'cloud_fakes.dart';

Future<CloudController> startCloud(FakeCloudBackend backend, {int build = 6, InMemoryAppPreferences? prefs}) async {
  final cloud = CloudController(
    backend: backend,
    preferences: prefs ?? InMemoryAppPreferences(),
    info: AppInfo(version: '1.3.0', build: build),
    language: () => 'en',
  );
  addTearDown(cloud.dispose);
  await cloud.start();
  return cloud;
}

void main() {
  group('Today tab', () {
    testWidgets('asks once about install statistics and reports only after "Share"', (tester) async {
      final backend = FakeCloudBackend();
      final cloud = await startCloud(backend);
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(HomeScreen(controller: c, cloud: cloud)));
      await settle(tester);

      expect(find.byKey(const Key('stats-question')), findsOneWidget);
      expect(find.textContaining('Never your counts'), findsOneWidget);
      expect(backend.reports, isEmpty);

      await tester.tap(find.byKey(const Key('stats-yes')));
      await settle(tester);
      expect(backend.reports, hasLength(1));
      expect(find.byKey(const Key('stats-question')), findsNothing);
    });

    testWidgets('"No thanks" closes the question and sends nothing', (tester) async {
      final backend = FakeCloudBackend();
      final cloud = await startCloud(backend);
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(HomeScreen(controller: c, cloud: cloud)));
      await settle(tester);

      await tester.tap(find.byKey(const Key('stats-no')));
      await settle(tester);
      expect(find.byKey(const Key('stats-question')), findsNothing);
      expect(cloud.shareStats, isFalse);
      expect(backend.reports, isEmpty);
    });

    testWidgets('shows the owner\'s notice until dismissed, and "update available"', (tester) async {
      final backend = FakeCloudBackend(
        settings: const RemoteSettings(latestBuild: 7, notice: Notice(id: 'n1', title: 'Instagram changed', body: 'Update to keep counting Reels.')),
      );
      final cloud = await startCloud(backend);
      await cloud.setShareStats(false);
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(HomeScreen(controller: c, cloud: cloud)));
      await settle(tester);

      expect(find.byKey(const Key('update-available')), findsOneWidget);
      expect(find.text('Instagram changed'), findsOneWidget);
      expect(find.text('Update to keep counting Reels.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('notice-dismiss')));
      await settle(tester);
      expect(find.byKey(const Key('notice-card')), findsNothing);
      expect(find.byKey(const Key('update-available')), findsOneWidget);
    });

    testWidgets('is unchanged without a backend', (tester) async {
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(HomeScreen(controller: c)));
      await settle(tester);
      expect(find.byKey(const Key('stats-question')), findsNothing);
      expect(find.byKey(const Key('today-total-count')), findsOneWidget);
    });
  });

  group('Forced update', () {
    testWidgets('a retired build sees only "Please update"', (tester) async {
      final cloud = await startCloud(FakeCloudBackend(settings: const RemoteSettings(minBuild: 7, latestBuild: 7)));
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(AppShell(controller: c, appVersion: '1.3.0', cloud: cloud)));
      await settle(tester);
      expect(find.text('Please update ScrollLess'), findsOneWidget);
      expect(find.byKey(const Key('update-now')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('a current build, and a project without the backend, see the app', (tester) async {
      for (final backend in [FakeCloudBackend(settings: const RemoteSettings(minBuild: 6, latestBuild: 6)), FakeCloudBackend(available: false)]) {
        final cloud = await startCloud(backend);
        final c = makeController();
        await c.start();
        await tester.pumpWidget(wrap(AppShell(key: UniqueKey(), controller: c, appVersion: '1.3.0', cloud: cloud)));
        await settle(tester);
        expect(find.text('Please update ScrollLess'), findsNothing);
        expect(find.byType(NavigationBar), findsOneWidget);
      }
    });
  });

  group('Settings', () {
    Future<(FakeCloudBackend, CloudController)> open(WidgetTester tester, {FakeCloudBackend? backend, FakeAdminBackend? admin}) async {
      final b = backend ?? FakeCloudBackend();
      final cloud = await startCloud(b);
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(SettingsScreen(controller: c, appVersion: '1.3.0', cloud: cloud, admin: admin)));
      await settle(tester, 3);
      return (b, cloud);
    }

    testWidgets('the statistics switch reports, and turning it off deletes', (tester) async {
      final (backend, cloud) = await open(tester);
      final toggle = find.byKey(const Key('share-stats'));
      await reveal(tester, toggle);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

      await tester.tap(toggle);
      await settle(tester, 3);
      expect(cloud.shareStats, isTrue);
      expect(backend.reports, hasLength(1));

      await tester.tap(toggle);
      await settle(tester, 3);
      expect(cloud.shareStats, isFalse);
      expect(backend.deletes, 1);
    });

    testWidgets('announcements stay off when notifications are refused', (tester) async {
      final (backend, cloud) = await open(tester, backend: FakeCloudBackend()..permissionGranted = false);
      final toggle = find.byKey(const Key('announcements'));
      await reveal(tester, toggle);
      await tester.tap(toggle);
      await settle(tester, 3);
      expect(cloud.announcements, isFalse);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      expect(find.textContaining('Announcements stay off'), findsOneWidget);

      backend.permissionGranted = true;
      await tester.tap(toggle);
      await settle(tester, 3);
      expect(cloud.announcements, isTrue);
      expect(backend.subscribed, isTrue);
    });

    testWidgets('seven taps on the version open the owner console; six do not', (tester) async {
      await open(tester, admin: FakeAdminBackend());
      final version = find.byKey(const Key('version-tile'));
      await reveal(tester, version);
      for (var i = 0; i < 6; i++) {
        await tester.tap(version);
      }
      await tester.pumpAndSettle();
      expect(find.text('Owner console'), findsNothing);

      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(find.text('Owner console'), findsOneWidget);
      expect(find.byKey(const Key('admin-sign-in')), findsOneWidget);
    });

    testWidgets('without a backend there is no Developer section and the version does nothing', (tester) async {
      final c = makeController();
      await c.start();
      await tester.pumpWidget(wrap(SettingsScreen(controller: c, appVersion: '1.2.0')));
      await settle(tester, 3);
      expect(find.text('Developer', skipOffstage: false), findsNothing);
      final version = find.byKey(const Key('version-tile'));
      await reveal(tester, version);
      for (var i = 0; i < 8; i++) {
        await tester.tap(version);
      }
      await tester.pumpAndSettle();
      expect(find.text('Owner console'), findsNothing);
    });
  });

  group('Feedback', () {
    testWidgets('sends what was typed and closes', (tester) async {
      final backend = FakeCloudBackend();
      final cloud = await startCloud(backend);
      await tester.pumpWidget(wrap(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FeedbackScreen(cloud: cloud))),
            child: const Text('open'),
          ),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('feedback-send')));
      await tester.pump();
      expect(find.text('Write a few words first.'), findsOneWidget);
      expect(backend.feedback, isEmpty);

      await tester.tap(find.text('Problem'));
      await tester.enterText(find.byKey(const Key('feedback-text')), 'The widget shows yesterday');
      await tester.tap(find.byKey(const Key('feedback-send')));
      await tester.pumpAndSettle();
      expect(backend.feedback.single.kind, FeedbackKind.problem);
      expect(backend.feedback.single.text, 'The widget shows yesterday');
      expect(find.byType(FeedbackScreen), findsNothing);
      expect(find.text('Sent. Thank you!'), findsOneWidget);
    });

    testWidgets('says so when it could not be sent, and keeps the text', (tester) async {
      final cloud = await startCloud(FakeCloudBackend(available: false));
      await tester.pumpWidget(wrap(FeedbackScreen(cloud: cloud)));
      await tester.enterText(find.byKey(const Key('feedback-text')), 'Hello');
      await tester.tap(find.byKey(const Key('feedback-send')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not send it'), findsOneWidget);
      expect(find.text('Hello'), findsOneWidget);
    });
  });
}
