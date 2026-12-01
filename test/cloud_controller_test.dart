import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/app/cloud_controller.dart';
import 'package:scroll_less/src/cloud/cloud_backend.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';
import 'package:scroll_less/src/data/preferences.dart';

import 'cloud_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var now = DateTime(2026, 12, 1, 9);
  setUp(() => now = DateTime(2026, 12, 1, 9));

  CloudController make(CloudBackend backend, InMemoryAppPreferences prefs, {int build = 6, List<String>? opened, String lang = 'en'}) {
    final c = CloudController(
      backend: backend,
      preferences: prefs,
      info: AppInfo(version: '1.3.0', build: build),
      clock: () => now,
      language: () => lang,
      openLink: opened?.add,
    );
    addTearDown(c.dispose);
    return c;
  }

  group('install statistics', () {
    test('nothing is reported until the user says yes', () async {
      final backend = FakeCloudBackend(), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      expect(c.shareStats, isNull);
      await c.sync();
      await c.sync();
      expect(backend.reports, isEmpty);

      await c.setShareStats(true);
      expect(backend.reports.single.toFields(), {'v': '1.3.0', 'build': 6, 'lang': 'en', 'np': false});
    });

    test('"no" is remembered and never reports', () async {
      final backend = FakeCloudBackend(), prefs = InMemoryAppPreferences();
      await (make(backend, prefs)..start()).setShareStats(false);
      final again = make(backend, prefs);
      await again.start();
      expect(again.shareStats, isFalse);
      await again.sync();
      expect(backend.reports, isEmpty);
    });

    test('one write a day, and one more when something it reports changes', () async {
      final backend = FakeCloudBackend(), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      await c.setShareStats(true);
      await c.sync();
      await c.sync();
      expect(backend.reports, hasLength(1));

      now = DateTime(2026, 12, 1, 23, 50);
      await c.sync();
      expect(backend.reports, hasLength(1));

      now = DateTime(2026, 12, 2, 0, 10);
      await c.sync();
      expect(backend.reports, hasLength(2));

      // A new app start on the same day with a new build (an update) writes again.
      final updated = make(backend, prefs, build: 7);
      await updated.start();
      expect(backend.reports, hasLength(3));
      expect(backend.reports.last.build, 7);
    });

    test('a failed write is tried again the next time', () async {
      final backend = FakeCloudBackend(available: false), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      await c.setShareStats(true);
      expect(backend.reports, isEmpty);
      backend.available = true;
      await c.sync();
      expect(backend.reports, hasLength(1));
    });

    test('turning it off deletes what was sent and stops reporting', () async {
      final backend = FakeCloudBackend(), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      await c.setShareStats(true);
      await c.setShareStats(false);
      expect(backend.deletes, 1);
      now = DateTime(2026, 12, 5);
      await c.sync();
      expect(backend.reports, hasLength(1));

      // Turning it back on reports again at once, even on the same day.
      now = DateTime(2026, 12, 1, 9);
      await c.setShareStats(true);
      expect(backend.reports, hasLength(2));
    });
  });

  group('remote settings', () {
    const forced = RemoteSettings(minBuild: 7, latestBuild: 7, notice: Notice(id: 'n1', title: 'Hello', body: 'World'));

    test('a project without the backend changes nothing', () async {
      final backend = FakeCloudBackend(available: false), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      expect(c.update, UpdateStatus.none);
      expect(c.notice, isNull);
      expect(await c.sendFeedback(FeedbackKind.idea, 'hi'), isFalse);
      expect(await c.setAnnouncements(true), isFalse);
      expect(c.announcements, isFalse);
    });

    test('forced update and notice come from the settings document', () async {
      final c = make(FakeCloudBackend(settings: forced), InMemoryAppPreferences());
      await c.start();
      expect(c.update, UpdateStatus.required);
      expect(c.notice!.title, 'Hello');
    });

    test('the last settings keep applying offline, and are replaced when read again', () async {
      final prefs = InMemoryAppPreferences();
      await make(FakeCloudBackend(settings: forced), prefs).start();

      final offline = make(FakeCloudBackend(available: false), prefs);
      await offline.start();
      expect(offline.update, UpdateStatus.required);
      expect(offline.notice!.id, 'n1');

      // The owner lowers the bar again: the lock goes away on the next read.
      final lifted = make(FakeCloudBackend(settings: RemoteSettings.none), prefs);
      await lifted.start();
      expect(lifted.update, UpdateStatus.none);
      expect(lifted.notice, isNull);
    });

    test('a dismissed notice stays dismissed until the owner writes a new one', () async {
      final backend = FakeCloudBackend(settings: forced), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      await c.dismissNotice();
      expect(c.notice, isNull);

      final next = make(backend, prefs);
      await next.start();
      expect(next.notice, isNull);

      backend.settings = const RemoteSettings(notice: Notice(id: 'n2', title: 'New', body: ''));
      await next.sync();
      expect(next.notice!.id, 'n2');
    });

    test('coming back to the app re-reads settings, but not more than once an hour', () async {
      final backend = FakeCloudBackend(settings: RemoteSettings.none), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      final before = backend.settingsReads;
      Future<void> resume() async {
        c.didChangeAppLifecycleState(AppLifecycleState.paused);
        c.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await Future<void>.delayed(Duration.zero);
      }

      await resume();
      now = now.add(const Duration(minutes: 59));
      await resume();
      expect(backend.settingsReads, before);

      now = now.add(const Duration(minutes: 2));
      await resume();
      expect(backend.settingsReads, before + 1);
    });

    test('a failed read is tried again on the next return to the app', () async {
      final backend = FakeCloudBackend(available: false), prefs = InMemoryAppPreferences();
      final c = make(backend, prefs);
      await c.start();
      final before = backend.settingsReads;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(backend.settingsReads, before + 1);
    });
  });

  group('announcements', () {
    test('turning on subscribes, is remembered, and is part of the install record', () async {
      final backend = FakeCloudBackend(), prefs = InMemoryAppPreferences(), opened = <String>[];
      final c = make(backend, prefs, opened: opened);
      await c.start();
      await c.setShareStats(true);
      expect(await c.setAnnouncements(true), isTrue);
      expect(backend.subscribed, isTrue);
      expect(backend.reports.last.announcements, isTrue);

      backend.opened!('https://example.com/news');
      expect(opened, ['https://example.com/news']);

      final again = make(backend, prefs, opened: opened);
      await again.start();
      expect(again.announcements, isTrue);

      expect(await again.setAnnouncements(false), isFalse);
      expect(backend.subscribed, isFalse);
      expect(backend.reports.last.announcements, isFalse);
    });

    test('a refused notification permission leaves them off', () async {
      final backend = FakeCloudBackend()..permissionGranted = false;
      final c = make(backend, InMemoryAppPreferences());
      await c.start();
      expect(await c.setAnnouncements(true), isFalse);
      expect(c.announcements, isFalse);
    });

    test('announcements alone do not create an install record', () async {
      final backend = FakeCloudBackend();
      final c = make(backend, InMemoryAppPreferences());
      await c.start();
      await c.setAnnouncements(true);
      expect(backend.reports, isEmpty);
    });
  });

  test('feedback is trimmed and sent with the version and language only', () async {
    final backend = FakeCloudBackend();
    final c = make(backend, InMemoryAppPreferences(), lang: 'hi');
    await c.start();
    expect(await c.sendFeedback(FeedbackKind.problem, '  Shorts are counted twice  '), isTrue);
    final sent = backend.feedback.single;
    expect([sent.kind, sent.text], [FeedbackKind.problem, 'Shorts are counted twice']);
    expect(sent.from.toFields(), {'v': '1.3.0', 'build': 6, 'lang': 'hi', 'np': false});
    // Sending feedback is not agreeing to statistics.
    expect(backend.reports, isEmpty);
  });
}
