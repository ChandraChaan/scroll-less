import 'cloud_models.dart';

/// The numbers on the owner console's Overview, worked out from install records. Pure functions
/// over plain rows, so they are tested without Firebase (test/admin_stats_test.dart).
///
/// An install record holds a first-seen and a last-seen time, the app version and the device
/// language, nothing else, so everything here is a count of installs.
class AdminStats {
  AdminStats._({
    required this.installs,
    required this.newToday,
    required this.new7,
    required this.new30,
    required this.activeToday,
    required this.active7,
    required this.active30,
    required this.cameBack,
    required this.announcements,
    required this.versions,
    required this.languages,
    required this.days,
  });

  final int installs;
  final int newToday, new7, new30;
  final int activeToday, active7, active30;

  /// Installs seen again on a later day than their first.
  final int cameBack;

  /// Installs with announcements turned on: who a push reaches.
  final int announcements;

  /// Most common first.
  final List<MapEntry<String, int>> versions, languages;

  /// The last 14 days, oldest first.
  final List<DayCount> days;

  double get cameBackShare => installs == 0 ? 0 : cameBack / installs;

  factory AdminStats.from(List<InstallRow> rows, DateTime now) {
    final today = _day(now);
    int ago(DateTime? t) => t == null ? 1 << 20 : today.difference(_day(t)).inDays;
    var newToday = 0, new7 = 0, new30 = 0, activeToday = 0, active7 = 0, active30 = 0, cameBack = 0, announcements = 0;
    final versions = <String, int>{}, languages = <String, int>{};
    final days = [for (var i = 13; i >= 0; i--) DayCount(today.subtract(Duration(days: i)))];
    for (final r in rows) {
      final first = ago(r.firstSeen), last = ago(r.lastSeen);
      if (first == 0) newToday++;
      if (first < 7) new7++;
      if (first < 30) new30++;
      if (last == 0) activeToday++;
      if (last < 7) active7++;
      if (last < 30) active30++;
      if (r.firstSeen != null && r.lastSeen != null && _day(r.lastSeen!).isAfter(_day(r.firstSeen!))) cameBack++;
      if (r.announcements) announcements++;
      versions.update(r.version.isEmpty ? 'unknown' : r.version, (n) => n + 1, ifAbsent: () => 1);
      languages.update(r.language.isEmpty ? 'unknown' : r.language, (n) => n + 1, ifAbsent: () => 1);
      if (first >= 0 && first < 14) days[13 - first].installed++;
      if (last >= 0 && last < 14) days[13 - last].lastSeen++;
    }
    return AdminStats._(
      installs: rows.length,
      newToday: newToday,
      new7: new7,
      new30: new30,
      activeToday: activeToday,
      active7: active7,
      active30: active30,
      cameBack: cameBack,
      announcements: announcements,
      versions: _ranked(versions),
      languages: _ranked(languages),
      days: days,
    );
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  static List<MapEntry<String, int>> _ranked(Map<String, int> m) => m.entries.toList()
    ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
}

/// One day on the Overview chart: installs first seen that day, and installs whose latest visit
/// was that day (an install seen again later moves to the later day).
class DayCount {
  DayCount(this.day);
  final DateTime day;
  int installed = 0;
  int lastSeen = 0;
}
