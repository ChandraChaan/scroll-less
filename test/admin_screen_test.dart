import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';
import 'package:scroll_less/src/ui/admin/admin_app_tab.dart';
import 'package:scroll_less/src/ui/admin/admin_feedback_tab.dart';
import 'package:scroll_less/src/ui/admin/admin_overview_tab.dart';
import 'package:scroll_less/src/ui/admin/admin_screen.dart';
import 'package:scroll_less/src/ui/admin/admin_send_tab.dart';

import 'app_test.dart' show wrap;
import 'cloud_fakes.dart';

const info = AppInfo(version: '1.3.0', build: 6);

Future<void> openConsole(WidgetTester tester, FakeAdminBackend backend) async {
  await tester.pumpWidget(wrap(AdminScreen(backend: backend, info: info)));
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('admin-sign-in')));
  await tester.pumpAndSettle();
}

/// A screen tall enough that the whole form is built (list views build lazily).
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> show(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  group('Gate', () {
    testWidgets('signed out: only the sign-in page', (tester) async {
      await openConsole(tester, FakeAdminBackend());
      expect(find.byKey(const Key('admin-sign-in')), findsOneWidget);
      expect(find.text('Overview'), findsNothing);
    });

    testWidgets('an account that is not an admin sees its id and nothing else; signing out forgets it', (tester) async {
      final backend = FakeAdminBackend(account: const AdminUser(uid: 'stranger', email: 'curious@example.com'))
        ..installRows = [const InstallRow(id: 'a')]
        ..feedbackItems = [const FeedbackItem(id: 'f', kind: FeedbackKind.idea, text: 'secret')];
      await openConsole(tester, backend);
      await signIn(tester);

      expect(find.text('curious@example.com is not an admin.'), findsOneWidget);
      expect(find.text('Account id: stranger'), findsOneWidget);
      expect(find.text('Overview'), findsNothing);
      expect(find.text('secret'), findsNothing);

      await tester.tap(find.byKey(const Key('admin-sign-out')));
      await tester.pumpAndSettle();
      expect(backend.forgotten, ['stranger']);
      expect(find.byKey(const Key('admin-sign-in')), findsOneWidget);
    });

    testWidgets('"Check again" lets the owner in once the claim is granted', (tester) async {
      final backend = FakeAdminBackend(admins: {});
      await openConsole(tester, backend);
      await signIn(tester);
      expect(find.textContaining('is not an admin'), findsOneWidget);

      await tester.tap(find.byKey(const Key('admin-check-again')));
      await tester.pumpAndSettle();
      expect(find.textContaining('is not an admin'), findsOneWidget);

      backend.admins = {'owner'};
      await tester.tap(find.byKey(const Key('admin-check-again')));
      await tester.pumpAndSettle();
      expect(find.text('Overview'), findsOneWidget);
      expect(backend.forgotten, isEmpty);
    });

    testWidgets('a failed sign-in is explained', (tester) async {
      final backend = FakeAdminBackend()..signInError = 'Google sign-in failed (clientConfigurationError).';
      await openConsole(tester, backend);
      await signIn(tester);
      expect(find.textContaining('clientConfigurationError'), findsOneWidget);
      expect(find.byKey(const Key('admin-sign-in')), findsOneWidget);
    });

    testWidgets('the owner gets the four tabs and can sign out without being forgotten', (tester) async {
      final backend = FakeAdminBackend();
      await openConsole(tester, backend);
      await signIn(tester);
      for (final tab in ['Overview', 'Feedback', 'Send', 'App']) {
        expect(find.widgetWithText(Tab, tab), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('admin-dashboard-sign-out')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('admin-sign-in')), findsOneWidget);
      expect(backend.forgotten, isEmpty);
    });

    testWidgets('the tabs show nothing to a non-admin even without the gate', (tester) async {
      // The gate is not the lock: the backend (the Firestore rules, in the real app) refuses.
      final backend = FakeAdminBackend(account: const AdminUser(uid: 'stranger'))
        ..installRows = [const InstallRow(id: 'a', version: '9.9.9')]
        ..feedbackItems = [const FeedbackItem(id: 'f', kind: FeedbackKind.idea, text: 'secret')];
      await backend.signIn();
      for (final tab in [
        AdminOverviewTab(backend: backend),
        AdminFeedbackTab(backend: backend),
        AdminAppTab(backend: backend, info: info),
      ]) {
        await tester.pumpWidget(wrap(Scaffold(key: UniqueKey(), body: tab)));
        await tester.pumpAndSettle();
        expect(find.textContaining('Firebase refused'), findsOneWidget);
        expect(find.text('secret'), findsNothing);
        expect(find.text('9.9.9'), findsNothing);
      }
    });
  });

  group('Overview', () {
    testWidgets('counts installs by day, version and language', (tester) async {
      final now = DateTime(2026, 12, 1, 18);
      final backend = FakeAdminBackend()
        ..installRows = [
          InstallRow(id: 'a', firstSeen: now, lastSeen: now, version: '1.3.0', language: 'en'),
          InstallRow(id: 'b', firstSeen: DateTime(2026, 11, 20), lastSeen: now, version: '1.3.0', language: 'hi'),
          InstallRow(id: 'c', firstSeen: DateTime(2026, 10, 1), lastSeen: DateTime(2026, 10, 1), version: '1.2.0', language: 'en'),
        ];
      await backend.signIn();
      await tester.pumpWidget(wrap(Scaffold(body: AdminOverviewTab(backend: backend, clock: () => now))));
      await tester.pumpAndSettle();

      String tile(String key) => tester.widget<Text>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)).first).data!;
      expect(tile('stat-installs'), '3');
      expect(tile('stat-active-today'), '2');
      expect(find.text('1.3.0', skipOffstage: false), findsOneWidget);
      expect(find.text('hi', skipOffstage: false), findsOneWidget);
    });
  });

  group('Feedback', () {
    testWidgets('new items are filed with a note, or deleted', (tester) async {
      final backend = FakeAdminBackend()
        ..feedbackItems = [
          FeedbackItem(id: 'f1', kind: FeedbackKind.problem, text: 'Shorts counted twice', at: DateTime(2026, 12, 1, 9), version: '1.3.0', language: 'en'),
          const FeedbackItem(id: 'f2', kind: FeedbackKind.praise, text: 'Love the widget', status: 'replied'),
        ];
      await backend.signIn();
      await tester.pumpWidget(wrap(Scaffold(body: AdminFeedbackTab(backend: backend))));
      await tester.pumpAndSettle();

      expect(find.text('Shorts counted twice'), findsOneWidget);
      expect(find.text('Love the widget'), findsNothing); // the list opens on "new"

      await tester.tap(find.byKey(const Key('file-f1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('file-note')), 'Fixed in 1.3.1');
      await tester.tap(find.byKey(const Key('file-save')));
      await tester.pumpAndSettle();
      final filed = backend.feedbackItems.firstWhere((f) => f.id == 'f1');
      expect([filed.status, filed.note], ['fixed', 'Fixed in 1.3.1']);
      expect(find.text('Shorts counted twice'), findsNothing);
      expect(find.text('Nothing here.'), findsOneWidget);

      await tester.tap(find.textContaining('All 2'));
      await tester.pumpAndSettle();
      expect(find.text('Note: Fixed in 1.3.1'), findsOneWidget);
      expect(find.text('Love the widget'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(backend.feedbackItems.map((f) => f.id), ['f1']);
    });
  });

  group('App tab', () {
    Future<FakeAdminBackend> open(WidgetTester tester, {RemoteSettings stored = const RemoteSettings(minBuild: 5, latestBuild: 6)}) async {
      tallScreen(tester);
      final backend = FakeAdminBackend()..stored = stored;
      await backend.signIn();
      await tester.pumpWidget(wrap(Scaffold(body: AdminAppTab(backend: backend, info: info))));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> save(WidgetTester tester) async {
      await show(tester, find.byKey(const Key('app-save')));
      await tester.tap(find.byKey(const Key('app-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('saves a notice and the newest build without asking', (tester) async {
      final backend = await open(tester);
      await tester.enterText(find.byKey(const Key('app-latest')), '7');
      await tester.enterText(find.byKey(const Key('app-notice-title')), 'Instagram changed');
      await tester.enterText(find.byKey(const Key('app-notice-body')), 'Update to keep counting Reels.');
      await save(tester);

      expect([backend.stored.minBuild, backend.stored.latestBuild], [5, 7]);
      expect(backend.stored.notice!.title, 'Instagram changed');
      expect(backend.stored.notice!.id, isNotEmpty);
      expect(find.textContaining('Saved.'), findsOneWidget);
    });

    testWidgets('refuses a forced-update build above the newest build', (tester) async {
      final backend = await open(tester);
      await tester.enterText(find.byKey(const Key('app-min')), '9');
      await save(tester);
      expect(find.byKey(const Key('app-error')), findsOneWidget);
      expect(backend.stored.minBuild, 5);

      await tester.enterText(find.byKey(const Key('app-min')), 'six');
      await save(tester);
      expect(find.textContaining('whole numbers'), findsOneWidget);
      expect(backend.stored.minBuild, 5);
    });

    testWidgets('raising the forced-update build asks first and says when it locks this phone', (tester) async {
      final backend = await open(tester);
      await tester.enterText(find.byKey(const Key('app-latest')), '7');
      await tester.enterText(find.byKey(const Key('app-min')), '7');
      await save(tester);
      expect(find.text('Force an update?'), findsOneWidget);
      expect(find.textContaining('That includes this phone (build 6)'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(backend.stored.minBuild, 5);

      await save(tester);
      await tester.tap(find.byKey(const Key('app-force-confirm')));
      await tester.pumpAndSettle();
      expect([backend.stored.minBuild, backend.stored.latestBuild], [7, 7]);
    });

    testWidgets('an unchanged notice keeps its id, an edited one gets a new id, a cleared one is removed', (tester) async {
      final backend = await open(tester, stored: const RemoteSettings(minBuild: 5, latestBuild: 6, notice: Notice(id: 'n1', title: 'Hello', body: 'World')));
      await save(tester);
      expect(backend.stored.notice!.id, 'n1');

      await tester.enterText(find.byKey(const Key('app-notice-body')), 'Everyone');
      await save(tester);
      expect(backend.stored.notice!.id, isNot('n1'));

      await tester.enterText(find.byKey(const Key('app-notice-title')), '');
      await save(tester);
      expect(find.textContaining('needs a title'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('app-notice-body')), '');
      await save(tester);
      expect(backend.stored.notice, isNull);
    });
  });

  group('Send', () {
    Future<FakeAdminBackend> open(WidgetTester tester) async {
      tallScreen(tester);
      final backend = FakeAdminBackend();
      await backend.signIn();
      await tester.pumpWidget(wrap(Scaffold(body: AdminSendTab(backend: backend))));
      await tester.pumpAndSettle();
      return backend;
    }

    Future<void> press(WidgetTester tester, String key) async {
      await show(tester, find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('push-status'))).data!;

    testWidgets('nothing goes out without a title, a message and an https link', (tester) async {
      final backend = await open(tester);
      await press(tester, 'push-send');
      expect(status(tester), 'Write a title.');
      await tester.enterText(find.byKey(const Key('push-title')), 'Update');
      await press(tester, 'push-reach');
      expect(status(tester), 'Write a message.');
      await tester.enterText(find.byKey(const Key('push-body')), 'A new version is out');
      await tester.enterText(find.byKey(const Key('push-link')), 'http://example.com');
      await press(tester, 'push-test');
      expect(status(tester), contains('https://'));
      expect(backend.sentPushes, isEmpty);
      expect(backend.dryRuns, isEmpty);
    });

    testWidgets('reach check sends nothing; test goes to this phone; a broadcast asks first', (tester) async {
      final backend = await open(tester);
      await tester.enterText(find.byKey(const Key('push-title')), 'Update');
      await tester.enterText(find.byKey(const Key('push-body')), 'A new version is out');

      await press(tester, 'push-reach');
      expect(status(tester), contains('Nothing was sent. 3 installs'));
      expect(backend.sentPushes, isEmpty);

      await press(tester, 'push-test');
      expect(backend.sentPushes.single.test, isTrue);

      await press(tester, 'push-send');
      expect(find.text('Send to everyone?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(backend.sentPushes, hasLength(1));

      await press(tester, 'push-send');
      await tester.tap(find.byKey(const Key('send-confirm')));
      await tester.pumpAndSettle();
      expect(backend.sentPushes, hasLength(2));
      expect([backend.sentPushes.last.test, backend.sentPushes.last.title, backend.sentPushes.last.force], [false, 'Update', false]);
      expect(status(tester), contains('Sent.'));
    });

    testWidgets('a refusal from the function (quiet hours) is shown as it is', (tester) async {
      final backend = await open(tester)..pushError = 'Quiet hours (9 PM–6 AM India time): send in the morning, or tick "Send anyway".';
      await tester.enterText(find.byKey(const Key('push-title')), 'Update');
      await tester.enterText(find.byKey(const Key('push-body')), 'A new version is out');
      await press(tester, 'push-send');
      await tester.tap(find.byKey(const Key('send-confirm')));
      await tester.pumpAndSettle();
      expect(status(tester), contains('Quiet hours'));
      expect(backend.sentPushes, isEmpty);
    });
  });
}
