/// Plain values shared by the app, the owner console and their tests. No Firebase types here, so
/// everything built on them runs against fakes.
library;

/// Version name and build number of the running app.
class AppInfo {
  const AppInfo({required this.version, required this.build});
  final String version;
  final int build;
}

/// The whole of what an install reports about itself (Firestore `installs/{id}`), next to the
/// server's first-seen and last-seen times. Nothing the app counts is ever part of it.
class InstallReport {
  const InstallReport({required this.version, required this.build, required this.language, required this.announcements});
  final String version;
  final int build;
  final String language;
  final bool announcements;

  /// Exactly what is written, next to the server's `firstSeen` and `lastSeen` times. The Firestore
  /// rules accept these fields and no others (test/backend_contract_test.dart keeps the two in step).
  Map<String, Object> toFields() => {'v': version, 'build': build, 'lang': language, 'np': announcements};

  /// Changes when there is something new to write: a new day, version, language or announcements choice.
  String signature(DateTime day) =>
      '${day.year}-${day.month}-${day.day}|$version|$build|$language|${announcements ? 1 : 0}';
}

enum FeedbackKind {
  idea('Idea'),
  problem('Problem'),
  praise('Praise');

  const FeedbackKind(this.label);
  final String label;

  static FeedbackKind parse(Object? v) => values.firstWhere((k) => k.name == v, orElse: () => idea);
}

/// An in-app announcement from the owner, shown as a card on the Today tab until dismissed.
class Notice {
  const Notice({required this.id, required this.title, required this.body, this.link = ''});
  final String id;
  final String title;
  final String body;
  final String link;

  static Notice? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final title = '${raw['title'] ?? ''}'.trim();
    if (id.isEmpty || title.isEmpty) return null;
    final link = '${raw['link'] ?? ''}'.trim();
    return Notice(id: id, title: title, body: '${raw['body'] ?? ''}'.trim(), link: link.startsWith('https://') ? link : '');
  }

  Map<String, Object> toMap() => {'id': id, 'title': title, 'body': body, if (link.isNotEmpty) 'link': link};
}

enum UpdateStatus { none, available, required }

/// Remote settings (Firestore `config/app`): which builds must update, which may, and one notice.
class RemoteSettings {
  const RemoteSettings({this.minBuild = 0, this.latestBuild = 0, this.notice});

  /// No document yet, or nothing reachable and nothing cached: no constraints at all.
  static const none = RemoteSettings();

  /// Builds below this one are asked to update before the app opens.
  final int minBuild;

  /// The newest build on Google Play; older builds see a gentle "update available" card.
  final int latestBuild;
  final Notice? notice;

  factory RemoteSettings.fromMap(Map<String, Object?> m) {
    int n(Object? v) => v is num && v >= 0 ? v.toInt() : 0;
    return RemoteSettings(minBuild: n(m['minBuild']), latestBuild: n(m['latestBuild']), notice: Notice.fromMap(m['notice']));
  }

  Map<String, Object> toMap() => {'minBuild': minBuild, 'latestBuild': latestBuild, if (notice != null) 'notice': notice!.toMap()};

  UpdateStatus updateFor(int build) {
    // A build that does not know its own number is never locked out.
    if (build <= 0) return UpdateStatus.none;
    if (build < minBuild) return UpdateStatus.required;
    if (build < latestBuild) return UpdateStatus.available;
    return UpdateStatus.none;
  }

  /// Why the console should refuse to save these settings, or null when they are fine.
  String? problem() {
    if (minBuild > latestBuild) return 'The forced-update build cannot be above the newest build on Google Play.';
    final n = notice;
    if (n != null && n.title.length > 80) return 'The notice title is longer than 80 characters.';
    if (n != null && n.body.length > 400) return 'The notice text is longer than 400 characters.';
    return null;
  }
}

/// One row of `installs`, as the owner console reads it.
class InstallRow {
  const InstallRow({required this.id, this.firstSeen, this.lastSeen, this.version = '', this.build = 0, this.language = '', this.announcements = false});
  final String id;
  final DateTime? firstSeen, lastSeen;
  final String version, language;
  final int build;
  final bool announcements;
}

class FeedbackItem {
  const FeedbackItem({
    required this.id,
    required this.kind,
    required this.text,
    this.at,
    this.version = '',
    this.language = '',
    this.status = 'new',
    this.note = '',
  });
  final String id;
  final FeedbackKind kind;
  final String text;
  final DateTime? at;
  final String version, language, status, note;

  bool get open => status == 'new';
}

const feedbackStatuses = ['new', 'replied', 'fixed'];

/// The signed-in account on the owner console.
class AdminUser {
  const AdminUser({required this.uid, this.email = ''});
  final String uid;
  final String email;
}

class PushRequest {
  const PushRequest({required this.title, required this.body, this.link = '', this.test = false, this.force = false});
  final String title, body, link;

  /// Only to the owner's own phone.
  final bool test;

  /// Send even in quiet hours (9 PM to 6 AM India time).
  final bool force;
}

class Campaign {
  const Campaign({required this.id, required this.title, this.body = '', this.audience = 'all', this.status = '', this.reach = 0, this.at});
  final String id, title, body, audience, status;
  final int reach;
  final DateTime? at;
}

/// A failure the console shows as it is (sign-in refused, the function not deployed, quiet hours…).
class CloudException implements Exception {
  const CloudException(this.message);
  final String message;
  @override
  String toString() => message;
}
