import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/cloud/admin_stats.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';

/// The Overview's numbers, from a small hand-made set of install records.
void main() {
  final now = DateTime(2026, 12, 1, 18);
  DateTime day(int ago, [int hour = 9]) => DateTime(2026, 12, 1, hour).subtract(Duration(days: ago));

  // a: installed today · b: installed 3 days ago, back today · c: installed 10 days ago, back 8 days ago
  // d: installed 40 days ago, never back · e: installed 40 days ago, back yesterday, older version
  final rows = [
    InstallRow(id: 'a', firstSeen: day(0), lastSeen: day(0, 17), version: '1.3.0', build: 6, language: 'en'),
    InstallRow(id: 'b', firstSeen: day(3), lastSeen: day(0), version: '1.3.0', build: 6, language: 'hi', announcements: true),
    InstallRow(id: 'c', firstSeen: day(10), lastSeen: day(8), version: '1.3.0', build: 6, language: 'en'),
    InstallRow(id: 'd', firstSeen: day(40), lastSeen: day(40, 20), version: '1.3.0', build: 6, language: 'te'),
    InstallRow(id: 'e', firstSeen: day(40), lastSeen: day(1), version: '1.2.0', build: 5, language: 'en', announcements: true),
  ];

  test('new, active and returning installs', () {
    final s = AdminStats.from(rows, now);
    expect(s.installs, 5);
    expect([s.newToday, s.new7, s.new30], [1, 2, 3]);
    expect([s.activeToday, s.active7, s.active30], [2, 3, 4]);
    expect(s.cameBack, 3); // b, c, e
    expect(s.cameBackShare, closeTo(0.6, 1e-9));
    expect(s.announcements, 2);
  });

  test('splits are ranked, most common first, ties by name', () {
    final s = AdminStats.from(rows, now);
    expect(s.versions.map((e) => '${e.key}:${e.value}'), ['1.3.0:4', '1.2.0:1']);
    expect(s.languages.map((e) => '${e.key}:${e.value}'), ['en:3', 'hi:1', 'te:1']);
  });

  test('the 14-day chart puts each install on its first day and its latest day', () {
    final s = AdminStats.from(rows, now);
    expect(s.days, hasLength(14));
    expect(s.days.last.day, DateTime(2026, 12, 1));
    expect(s.days.first.day, DateTime(2026, 11, 18));
    expect(s.days.map((d) => d.installed), [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1]);
    expect(s.days.map((d) => d.lastSeen), [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1, 2]);
  });

  test('a day starts at midnight, not 24 hours ago', () {
    final lateYesterday = InstallRow(id: 'x', firstSeen: DateTime(2026, 11, 30, 23, 59), lastSeen: DateTime(2026, 11, 30, 23, 59));
    final s = AdminStats.from([lateYesterday], DateTime(2026, 12, 1, 0, 5));
    expect(s.newToday, 0);
    expect(s.activeToday, 0);
    expect(s.new7, 1);
    expect(s.cameBack, 0);
  });

  test('empty and incomplete records do not break the numbers', () {
    final none = AdminStats.from(const [], now);
    expect(none.installs, 0);
    expect(none.cameBackShare, 0);
    expect(none.versions, isEmpty);

    final s = AdminStats.from(const [InstallRow(id: 'old')], now);
    expect(s.installs, 1);
    expect([s.new30, s.active30, s.cameBack], [0, 0, 0]);
    expect(s.versions.single.key, 'unknown');
    expect(s.languages.single.key, 'unknown');
  });
}
