import 'cloud_models.dart';

/// What an install may do with the ScrollLess backend. Abstract so the app is tested with a fake,
/// and so a project where Firestore or sign-in is not enabled yet simply answers "unavailable":
/// no method here throws.
abstract class CloudBackend {
  /// The remote settings, [RemoteSettings.none] when the owner has not written any, or null when
  /// they could not be read (offline, backend not set up).
  Future<RemoteSettings?> fetchSettings();

  /// Writes this install's record. False when it could not be written.
  Future<bool> reportInstall(InstallReport report);

  /// Removes everything this install sent: its record, its feedback and its anonymous id.
  Future<void> deleteMyData();

  /// False when it could not be sent.
  Future<bool> sendFeedback(FeedbackKind kind, String text, InstallReport from);

  /// Turns announcements on (asking for the notification permission) or off. Returns the new state.
  Future<bool> setAnnouncements(bool on);

  /// Calls [open] with the link of an announcement the user tapped, now or later.
  void onAnnouncementOpened(void Function(String link) open);
}

/// A build without a backend: tests, and the default before anything is wired.
class NoCloudBackend implements CloudBackend {
  const NoCloudBackend();
  @override
  Future<RemoteSettings?> fetchSettings() async => null;
  @override
  Future<bool> reportInstall(InstallReport report) async => false;
  @override
  Future<void> deleteMyData() async {}
  @override
  Future<bool> sendFeedback(FeedbackKind kind, String text, InstallReport from) async => false;
  @override
  Future<bool> setAnnouncements(bool on) async => false;
  @override
  void onAnnouncementOpened(void Function(String link) open) {}
}

/// What the owner console needs. Every read and write here is decided by the Firestore rules and
/// the sendPush function, never by the app: an account that is not an admin gets permission errors.
/// Methods throw [CloudException] with a message the console can show.
abstract class AdminBackend {
  /// The account signed in to the console, null when none. Emits the current value first.
  Stream<AdminUser?> get user;

  /// Google sign-in. Returns normally when the user cancels.
  Future<void> signIn();

  /// Signs out. With [forget], also deletes the account from the project: ScrollLess has no user
  /// accounts, so a Google account that is not the owner's is not kept.
  Future<void> signOut({bool forget = false});

  /// Asks Firebase, with a fresh token: the `admin` claim, or an `admins/{uid}` record.
  Future<bool> isAdmin();

  Future<List<InstallRow>> installs();
  Future<List<FeedbackItem>> feedback();
  Future<void> fileFeedback(String id, {required String status, String note = ''});
  Future<void> deleteFeedback(String id);
  Future<RemoteSettings> settings();
  Future<void> saveSettings(RemoteSettings settings);

  /// How many installs a broadcast would reach, without sending anything.
  Future<int> pushReach(PushRequest request);

  /// Sends it; returns the reach.
  Future<int> sendPush(PushRequest request);
  Future<List<Campaign>> campaigns();
}
