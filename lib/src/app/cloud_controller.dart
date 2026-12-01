import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../cloud/cloud_backend.dart';
import '../cloud/cloud_models.dart';
import '../data/preferences.dart';

/// The optional backend, as the screens see it: the anonymous install record (only once the user
/// agreed), remote settings (forced update, in-app notice), announcements and feedback.
///
/// What ScrollLess counts never passes through here. The install record is a version, a build
/// number, a language and an announcements flag (see [InstallReport]); the controller has no
/// access to the stats database at all.
class CloudController extends ChangeNotifier with WidgetsBindingObserver {
  CloudController({
    required this.backend,
    required this.preferences,
    required this.info,
    DateTime Function()? clock,
    String Function()? language,
    this.openLink,
  })  : _clock = clock ?? DateTime.now,
        _language = language ?? (() => WidgetsBinding.instance.platformDispatcher.locale.languageCode);

  static const _kShare = 'cloud_share_stats';
  static const _kReported = 'cloud_reported';
  static const _kSettings = 'cloud_settings';
  static const _kDismissed = 'cloud_notice_dismissed';
  static const _kAnnouncements = 'cloud_announcements';

  /// Coming back to the app re-reads the remote settings at most this often (an app start always reads).
  static const settingsMaxAge = Duration(hours: 1);

  final CloudBackend backend;
  final AppPreferences preferences;
  final AppInfo info;
  final DateTime Function() _clock;
  final String Function() _language;

  /// Opens the link of a tapped announcement or notice.
  final void Function(String link)? openLink;

  /// Null until the user answered the one-time question on the Today tab. Nothing is reported
  /// about this install unless this is true.
  bool? shareStats;
  bool announcements = false;
  RemoteSettings settings = RemoteSettings.none;
  String? _dismissedNotice;
  bool _started = false;
  bool _disposed = false;
  DateTime? _settingsReadAt;

  UpdateStatus get update => settings.updateFor(info.build);

  /// The owner's notice, unless this install already dismissed it.
  Notice? get notice => settings.notice?.id == _dismissedNotice ? null : settings.notice;

  InstallReport get _report =>
      InstallReport(version: info.version, build: info.build, language: _language(), announcements: announcements);

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    shareStats = switch (await preferences.string(_kShare)) { 'yes' => true, 'no' => false, _ => null };
    announcements = await preferences.string(_kAnnouncements) == 'on';
    _dismissedNotice = await preferences.string(_kDismissed);
    // The last settings read keep applying offline, so a forced update is not skipped by flight mode.
    final cached = await preferences.string(_kSettings);
    if (cached != null) {
      try {
        settings = RemoteSettings.fromMap((jsonDecode(cached) as Map).cast<String, Object?>());
      } catch (_) {}
    }
    _changed();
    if (announcements && openLink != null) backend.onAnnouncementOpened(openLink!);
    await sync();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync(onlyIfStale: true));
  }

  /// Reads the remote settings and, when the user agreed, writes the install record. With
  /// [onlyIfStale], settings read less than [settingsMaxAge] ago are kept.
  Future<void> sync({bool onlyIfStale = false}) async {
    final last = _settingsReadAt;
    final fresh = onlyIfStale && last != null && _clock().difference(last).abs() < settingsMaxAge;
    await Future.wait([if (!fresh) _refreshSettings(), _reportInstall()]);
  }

  Future<void> _refreshSettings() async {
    final fresh = await backend.fetchSettings();
    if (fresh == null) return;
    _settingsReadAt = _clock();
    settings = fresh;
    await preferences.setString(_kSettings, jsonEncode(fresh.toMap()));
    _changed();
  }

  /// At most one write a day, plus one when the version, language or announcements choice changes.
  Future<void> _reportInstall() async {
    if (shareStats != true) return;
    final signature = _report.signature(_clock());
    if (await preferences.string(_kReported) == signature) return;
    if (await backend.reportInstall(_report)) await preferences.setString(_kReported, signature);
  }

  /// The answer to "share anonymous install statistics?". Turning it off also removes what this
  /// install already sent.
  Future<void> setShareStats(bool on) async {
    shareStats = on;
    _changed();
    await preferences.setString(_kShare, on ? 'yes' : 'no');
    if (on) {
      await _reportInstall();
    } else {
      await preferences.setString(_kReported, null);
      await backend.deleteMyData();
    }
  }

  /// Returns the new state: false when the notification permission was refused or Firebase could
  /// not be reached.
  Future<bool> setAnnouncements(bool on) async {
    final result = await backend.setAnnouncements(on);
    announcements = on && result;
    _changed();
    await preferences.setString(_kAnnouncements, announcements ? 'on' : null);
    if (announcements && openLink != null) backend.onAnnouncementOpened(openLink!);
    await _reportInstall();
    return announcements;
  }

  Future<void> dismissNotice() async {
    final id = settings.notice?.id;
    if (id == null) return;
    _dismissedNotice = id;
    _changed();
    await preferences.setString(_kDismissed, id);
  }

  /// False when it could not be sent (offline, or the backend is not set up).
  Future<bool> sendFeedback(FeedbackKind kind, String text) => backend.sendFeedback(kind, text.trim(), _report);
}
