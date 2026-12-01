import 'dart:async';

import 'package:scroll_less/src/cloud/cloud_backend.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';

/// An install-side backend that records what the app asked of it.
class FakeCloudBackend implements CloudBackend {
  FakeCloudBackend({this.settings, this.available = true});

  /// What `config/app` holds; null stands for "could not be read".
  RemoteSettings? settings;

  /// False behaves like a project without Firestore or sign-in: everything fails quietly.
  bool available;
  bool permissionGranted = true;

  final reports = <InstallReport>[];
  final feedback = <({FeedbackKind kind, String text, InstallReport from})>[];
  int deletes = 0;
  int settingsReads = 0;
  bool subscribed = false;
  void Function(String link)? opened;

  @override
  Future<RemoteSettings?> fetchSettings() async {
    settingsReads++;
    return available ? settings : null;
  }

  @override
  Future<bool> reportInstall(InstallReport report) async {
    if (!available) return false;
    reports.add(report);
    return true;
  }

  @override
  Future<void> deleteMyData() async => deletes++;

  @override
  Future<bool> sendFeedback(FeedbackKind kind, String text, InstallReport from) async {
    if (!available) return false;
    feedback.add((kind: kind, text: text, from: from));
    return true;
  }

  @override
  Future<bool> setAnnouncements(bool on) async => subscribed = on && available && permissionGranted;

  @override
  void onAnnouncementOpened(void Function(String link) open) => opened = open;
}

/// The owner side. Like the real one, everything but sign-in is refused unless the signed-in
/// account is an admin: the fake stands in for the Firestore rules, so a screen that forgot its
/// gate would still get nothing.
class FakeAdminBackend implements AdminBackend {
  FakeAdminBackend({this.admins = const {'owner'}, this.account = const AdminUser(uid: 'owner', email: 'owner@example.com')});

  /// Account ids with the admin claim.
  Set<String> admins;

  /// The account Google sign-in hands back.
  AdminUser account;

  AdminUser? current;
  final _users = StreamController<AdminUser?>.broadcast();
  String? signInError;
  final forgotten = <String>[];

  List<InstallRow> installRows = [];
  List<FeedbackItem> feedbackItems = [];
  RemoteSettings stored = RemoteSettings.none;
  final sentPushes = <PushRequest>[];
  final dryRuns = <PushRequest>[];
  int reach = 3;
  String? pushError;

  void _require() {
    if (current == null || !admins.contains(current!.uid)) {
      throw const CloudException('Firebase refused: this account is not an admin, or the rules are not deployed.');
    }
  }

  @override
  Stream<AdminUser?> get user async* {
    yield current;
    yield* _users.stream;
  }

  @override
  Future<void> signIn() async {
    if (signInError != null) throw CloudException(signInError!);
    current = account;
    _users.add(current);
  }

  @override
  Future<void> signOut({bool forget = false}) async {
    if (forget && current != null) forgotten.add(current!.uid);
    current = null;
    _users.add(null);
  }

  @override
  Future<bool> isAdmin() async => current != null && admins.contains(current!.uid);

  @override
  Future<List<InstallRow>> installs() async {
    _require();
    return installRows;
  }

  @override
  Future<List<FeedbackItem>> feedback() async {
    _require();
    return feedbackItems;
  }

  @override
  Future<void> fileFeedback(String id, {required String status, String note = ''}) async {
    _require();
    feedbackItems = [
      for (final f in feedbackItems)
        f.id == id ? FeedbackItem(id: f.id, kind: f.kind, text: f.text, at: f.at, version: f.version, language: f.language, status: status, note: note) : f,
    ];
  }

  @override
  Future<void> deleteFeedback(String id) async {
    _require();
    feedbackItems = feedbackItems.where((f) => f.id != id).toList();
  }

  @override
  Future<RemoteSettings> settings() async {
    _require();
    return stored;
  }

  @override
  Future<void> saveSettings(RemoteSettings settings) async {
    _require();
    stored = settings;
  }

  @override
  Future<int> pushReach(PushRequest request) async {
    _require();
    dryRuns.add(request);
    return reach;
  }

  @override
  Future<int> sendPush(PushRequest request) async {
    _require();
    if (pushError != null) throw CloudException(pushError!);
    sentPushes.add(request);
    return request.test ? 1 : reach;
  }

  @override
  Future<List<Campaign>> campaigns() async {
    _require();
    return [for (final (i, p) in sentPushes.indexed) Campaign(id: 'c$i', title: p.title, audience: p.test ? 'test' : 'all', status: 'sent', reach: p.test ? 1 : reach)];
  }
}
