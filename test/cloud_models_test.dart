import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';

void main() {
  group('RemoteSettings', () {
    const s = RemoteSettings(minBuild: 5, latestBuild: 7);

    test('builds below minBuild must update, below latestBuild may', () {
      expect(s.updateFor(4), UpdateStatus.required);
      expect(s.updateFor(5), UpdateStatus.available);
      expect(s.updateFor(6), UpdateStatus.available);
      expect(s.updateFor(7), UpdateStatus.none);
      expect(s.updateFor(8), UpdateStatus.none);
    });

    test('no settings, or a build that does not know its number, is never locked out', () {
      expect(RemoteSettings.none.updateFor(1), UpdateStatus.none);
      expect(s.updateFor(0), UpdateStatus.none);
      expect(const RemoteSettings(minBuild: 99999, latestBuild: 99999).updateFor(0), UpdateStatus.none);
    });

    test('reads a document defensively', () {
      final r = RemoteSettings.fromMap({'minBuild': '9', 'latestBuild': -3, 'notice': 'hello', 'other': 1});
      expect([r.minBuild, r.latestBuild, r.notice], [0, 0, null]);
      final ok = RemoteSettings.fromMap({
        'minBuild': 5,
        'latestBuild': 6.0,
        'notice': {'id': 'n1', 'title': ' Hi ', 'body': 'There', 'link': 'http://insecure.example'},
      });
      expect([ok.minBuild, ok.latestBuild], [5, 6]);
      expect([ok.notice!.id, ok.notice!.title, ok.notice!.body, ok.notice!.link], ['n1', 'Hi', 'There', '']);
      expect(Notice.fromMap({'id': '', 'title': 'x'}), isNull);
      expect(Notice.fromMap({'id': 'a', 'title': ''}), isNull);
    });

    test('round-trips through its map', () {
      const full = RemoteSettings(minBuild: 5, latestBuild: 6, notice: Notice(id: 'n', title: 'T', body: 'B', link: 'https://example.com'));
      final back = RemoteSettings.fromMap(full.toMap());
      expect([back.minBuild, back.latestBuild, back.notice!.id, back.notice!.link], [5, 6, 'n', 'https://example.com']);
      expect(const RemoteSettings(minBuild: 1, latestBuild: 2).toMap().containsKey('notice'), isFalse);
    });

    test('refuses a forced-update build above the newest build', () {
      expect(const RemoteSettings(minBuild: 7, latestBuild: 6).problem(), contains('newest build'));
      expect(const RemoteSettings(minBuild: 6, latestBuild: 6).problem(), isNull);
      expect(RemoteSettings(latestBuild: 1, notice: Notice(id: 'n', title: 'x' * 81, body: '')).problem(), contains('title'));
      expect(RemoteSettings(latestBuild: 1, notice: Notice(id: 'n', title: 'x', body: 'y' * 401)).problem(), contains('text'));
    });
  });

  group('InstallReport', () {
    const r = InstallReport(version: '1.3.0', build: 6, language: 'en', announcements: false);

    test('carries a version, a build, a language and the announcements choice, nothing else', () {
      expect(r.toFields(), {'v': '1.3.0', 'build': 6, 'lang': 'en', 'np': false});
    });

    test('its signature changes with the day and with each field', () {
      final day = DateTime(2026, 12, 1, 9);
      final base = r.signature(day);
      expect(r.signature(DateTime(2026, 12, 1, 23)), base);
      expect(r.signature(DateTime(2026, 12, 2)), isNot(base));
      expect(const InstallReport(version: '1.3.1', build: 6, language: 'en', announcements: false).signature(day), isNot(base));
      expect(const InstallReport(version: '1.3.0', build: 7, language: 'en', announcements: false).signature(day), isNot(base));
      expect(const InstallReport(version: '1.3.0', build: 6, language: 'hi', announcements: false).signature(day), isNot(base));
      expect(const InstallReport(version: '1.3.0', build: 6, language: 'en', announcements: true).signature(day), isNot(base));
    });
  });

  test('an unknown feedback kind reads as an idea', () {
    expect(FeedbackKind.parse('problem'), FeedbackKind.problem);
    expect(FeedbackKind.parse('nonsense'), FeedbackKind.idea);
    expect(FeedbackKind.parse(null), FeedbackKind.idea);
  });
}
