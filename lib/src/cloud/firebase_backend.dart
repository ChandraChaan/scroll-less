import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'cloud_backend.dart';
import 'cloud_models.dart';

/// Every install that turned announcements on subscribes to this topic (functions/lib.js).
const announcementsTopic = 'announcements';

/// The owner's phone subscribes to this one from the console, for test sends (functions/lib.js).
const ownerTestTopic = 'owner-test';

/// Where the sendPush function runs (functions/index.js).
const functionsRegion = 'asia-south1';

/// The Google "web client" id sign-in needs. Normally read from google-services.json
/// (`default_web_client_id`, present once the Google provider is enabled and the file downloaded
/// again); a build can also pass it with `--dart-define=GOOGLE_SERVER_CLIENT_ID=…`.
const _serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

const _timeout = Duration(seconds: 12);

/// Nothing from the backend is kept on the phone: each read asks the server.
FirebaseFirestore _firestore(FirebaseApp app) {
  final db = FirebaseFirestore.instanceFor(app: app);
  if (_configured.add(app.name)) {
    try {
      db.settings = const Settings(persistenceEnabled: false);
    } catch (e) {
      debugPrint('ScrollLess cloud: Firestore settings: $e');
    }
  }
  return db;
}

final _configured = <String>{};

const _server = GetOptions(source: Source.server);

DateTime? _time(Object? v) => v is Timestamp ? v.toDate() : null;

/// The install side: an anonymous Firebase id, one `installs` record, feedback, remote settings.
///
/// The project may not have Firestore or anonymous sign-in enabled (it had neither when this was
/// written). Every call is bounded by a timeout and reports failure as a value, so the app behaves
/// exactly as before until the backend exists.
class FirebaseCloudBackend implements CloudBackend {
  FirebaseFirestore get _db => _firestore(Firebase.app());
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<String?> _uid({required bool create}) async {
    var user = _auth.currentUser;
    if (user == null && create) user = (await _auth.signInAnonymously().timeout(_timeout)).user;
    return user?.uid;
  }

  Future<T> _guard<T>(String what, T fallback, Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      debugPrint('ScrollLess cloud: $what: $e');
      return fallback;
    }
  }

  @override
  Future<RemoteSettings?> fetchSettings() => _guard('settings', null, () async {
        final snap = await _db.doc('config/app').get(_server).timeout(_timeout);
        final data = snap.data();
        return data == null ? RemoteSettings.none : RemoteSettings.fromMap(data);
      });

  @override
  Future<bool> reportInstall(InstallReport report) => _guard('install', false, () async {
        final uid = await _uid(create: true);
        if (uid == null) return false;
        final ref = _db.collection('installs').doc(uid);
        final data = <String, Object>{...report.toFields(), 'lastSeen': FieldValue.serverTimestamp()};
        // The rules treat an update of a missing record as a create and refuse it, so look first.
        final existing = await ref.get(_server).timeout(_timeout);
        if (existing.exists) {
          await ref.update(data).timeout(_timeout);
        } else {
          await ref.set({...data, 'firstSeen': FieldValue.serverTimestamp()}).timeout(_timeout);
        }
        return true;
      });

  @override
  Future<void> deleteMyData() => _guard('delete', null, () async {
        final user = _auth.currentUser;
        if (user == null) return;
        final mine = await _db.collection('feedback').where('uid', isEqualTo: user.uid).get(_server).timeout(_timeout);
        for (final d in mine.docs) {
          await d.reference.delete().timeout(_timeout);
        }
        await _db.collection('installs').doc(user.uid).delete().timeout(_timeout);
        try {
          await user.delete().timeout(_timeout);
        } catch (_) {
          await _auth.signOut();
        }
      });

  @override
  Future<bool> sendFeedback(FeedbackKind kind, String text, InstallReport from) => _guard('feedback', false, () async {
        final uid = await _uid(create: true);
        if (uid == null) return false;
        await _db.collection('feedback').add({
          'uid': uid,
          'at': FieldValue.serverTimestamp(),
          'kind': kind.name,
          'text': text,
          'v': from.version,
          'build': from.build,
          'lang': from.language,
          'done': false,
        }).timeout(_timeout);
        return true;
      });

  @override
  Future<bool> setAnnouncements(bool on) async {
    final messaging = FirebaseMessaging.instance;
    if (!on) {
      // Forget the registration altogether: nothing about this phone is left with Firebase. Each
      // step runs on its own, so one that fails does not leave the others undone.
      await _guard('announcements: unsubscribe', null, () => messaging.unsubscribeFromTopic(announcementsTopic).timeout(_timeout));
      // unregister(), which replaces deleteToken(), throws "API disabled" unless the manifest opts in
      // to Firebase's installation-id messaging, which this app does not use.
      // ignore: deprecated_member_use
      await _guard('announcements: delete token', null, () => messaging.deleteToken().timeout(_timeout));
      await _guard('announcements: auto-init off', null, () => messaging.setAutoInitEnabled(false));
      return false;
    }
    return _guard('announcements', false, () async {
      final permission = await messaging.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized) return false;
      await messaging.setAutoInitEnabled(true);
      await messaging.subscribeToTopic(announcementsTopic).timeout(_timeout);
      return true;
    });
  }

  @override
  void onAnnouncementOpened(void Function(String link) open) {
    void handle(RemoteMessage? m) {
      final link = m?.data['link'];
      if (link is String && link.startsWith('https://')) open(link);
    }

    unawaited(_guard('opened', null, () async {
      FirebaseMessaging.onMessageOpenedApp.listen(handle);
      handle(await FirebaseMessaging.instance.getInitialMessage());
    }));
  }
}

/// The owner console's side. It signs in on a second Firebase app instance, so the owner's Google
/// account never replaces the phone's anonymous install id (and the owner's phone stays one
/// install in the numbers).
class FirebaseAdminBackend implements AdminBackend {
  static const _appName = 'owner';
  FirebaseApp? _app;
  Future<void>? _google;

  Future<FirebaseApp> _owner() async {
    final existing = _app ?? Firebase.apps.where((a) => a.name == _appName).firstOrNull;
    return _app = existing ?? await Firebase.initializeApp(name: _appName, options: Firebase.app().options);
  }

  Future<FirebaseAuth> get _auth async => FirebaseAuth.instanceFor(app: await _owner());
  Future<FirebaseFirestore> get _db async => _firestore(await _owner());

  Future<void> _initGoogle() =>
      _google ??= GoogleSignIn.instance.initialize(serverClientId: _serverClientId.isEmpty ? null : _serverClientId);

  /// Turns Firebase's errors into a sentence for the console.
  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(const Duration(seconds: 30));
    } on CloudException {
      rethrow;
    } on TimeoutException {
      throw const CloudException('No answer from Firebase. Check the connection and try again.');
    } on FirebaseFunctionsException catch (e) {
      throw CloudException(switch (e.code) {
        'not-found' => 'The sendPush function is not deployed yet (docs/ADMIN.md).',
        'permission-denied' => 'This account is not allowed to do that.',
        _ => e.message ?? e.code,
      });
    } on FirebaseException catch (e) {
      throw CloudException(switch (e.code) {
        'permission-denied' => 'Firebase refused: this account is not an admin, or the rules are not deployed.',
        'unavailable' => 'Firebase is unreachable. Check the connection and try again.',
        'not-found' => 'Firestore is not set up on the project yet (docs/ADMIN.md).',
        _ => e.message ?? e.code,
      });
    }
  }

  @override
  Stream<AdminUser?> get user async* {
    final auth = await _auth;
    yield* auth.userChanges().map((u) => u == null || u.isAnonymous ? null : AdminUser(uid: u.uid, email: u.email ?? ''));
  }

  @override
  Future<void> signIn() async {
    try {
      await _initGoogle();
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw const CloudException('Google returned no ID token.');
      await (await _auth).signInWithCredential(GoogleAuthProvider.credential(idToken: token));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      throw CloudException('Google sign-in failed (${e.code.name}). Is Google sign-in enabled for the project (docs/ADMIN.md)?');
    } on FirebaseAuthException catch (e) {
      throw CloudException('Sign-in failed: ${e.message ?? e.code}');
    }
  }

  @override
  Future<void> signOut({bool forget = false}) async {
    final auth = await _auth;
    if (forget) {
      try {
        await auth.currentUser?.delete().timeout(_timeout);
      } catch (e) {
        debugPrint('ScrollLess admin: delete account: $e');
      }
    }
    try {
      await _initGoogle();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await auth.signOut();
  }

  @override
  Future<bool> isAdmin() => _run(() async {
        final current = (await _auth).currentUser;
        if (current == null) return false;
        final token = await current.getIdTokenResult(true);
        if (token.claims?['admin'] == true) return true;
        try {
          return (await (await _db).collection('admins').doc(current.uid).get(_server)).exists;
        } on FirebaseException {
          return false;
        }
      });

  @override
  Future<List<InstallRow>> installs() => _run(() async {
        final snap = await (await _db).collection('installs').orderBy('lastSeen', descending: true).limit(5000).get(_server);
        return [
          for (final d in snap.docs)
            InstallRow(
              id: d.id,
              firstSeen: _time(d.data()['firstSeen']),
              lastSeen: _time(d.data()['lastSeen']),
              version: '${d.data()['v'] ?? ''}',
              build: (d.data()['build'] as num?)?.toInt() ?? 0,
              language: '${d.data()['lang'] ?? ''}',
              announcements: d.data()['np'] == true,
            ),
        ];
      });

  @override
  Future<List<FeedbackItem>> feedback() => _run(() async {
        final snap = await (await _db).collection('feedback').orderBy('at', descending: true).limit(300).get(_server);
        return [
          for (final d in snap.docs)
            FeedbackItem(
              id: d.id,
              kind: FeedbackKind.parse(d.data()['kind']),
              text: '${d.data()['text'] ?? ''}',
              at: _time(d.data()['at']),
              version: '${d.data()['v'] ?? ''}',
              language: '${d.data()['lang'] ?? ''}',
              status: '${d.data()['status'] ?? (d.data()['done'] == true ? 'fixed' : 'new')}',
              note: '${d.data()['note'] ?? ''}',
            ),
        ];
      });

  @override
  Future<void> fileFeedback(String id, {required String status, String note = ''}) => _run(() async {
        await (await _db).collection('feedback').doc(id).update({'status': status, 'done': status != 'new', 'note': note});
      });

  @override
  Future<void> deleteFeedback(String id) => _run(() async => (await _db).collection('feedback').doc(id).delete());

  @override
  Future<RemoteSettings> settings() => _run(() async {
        final data = (await (await _db).doc('config/app').get(_server)).data();
        return data == null ? RemoteSettings.none : RemoteSettings.fromMap(data);
      });

  @override
  Future<void> saveSettings(RemoteSettings settings) => _run(() async {
        // Replaces the document, so a removed notice is really gone.
        await (await _db).doc('config/app').set({...settings.toMap(), 'updated': FieldValue.serverTimestamp()});
      });

  Future<int> _push(PushRequest r, {required bool dryRun}) => _run(() async {
        if (r.test && !dryRun) {
          // A test goes to the owner's topic, which this phone joins here. No token leaves the phone.
          final messaging = FirebaseMessaging.instance;
          final permission = await messaging.requestPermission();
          if (permission.authorizationStatus != AuthorizationStatus.authorized) {
            throw const CloudException('Allow notifications for ScrollLess on this phone to receive the test.');
          }
          await messaging.setAutoInitEnabled(true);
          await messaging.subscribeToTopic(ownerTestTopic);
        }
        final call = FirebaseFunctions.instanceFor(app: await _owner(), region: functionsRegion).httpsCallable('sendPush');
        final res = await call.call<Object?>({
          'title': r.title,
          'body': r.body,
          'link': r.link,
          'audience': {'type': r.test ? 'test' : 'all'},
          'dryRun': dryRun,
          'force': r.force,
        });
        final data = res.data;
        return data is Map ? (data['reach'] as num?)?.toInt() ?? 0 : 0;
      });

  @override
  Future<int> pushReach(PushRequest request) => _push(request, dryRun: true);

  @override
  Future<int> sendPush(PushRequest request) => _push(request, dryRun: false);

  @override
  Future<List<Campaign>> campaigns() => _run(() async {
        final snap = await (await _db).collection('campaigns').orderBy('at', descending: true).limit(30).get(_server);
        return [
          for (final d in snap.docs)
            Campaign(
              id: d.id,
              title: '${d.data()['title'] ?? ''}',
              body: '${d.data()['body'] ?? ''}',
              audience: '${d.data()['audience'] ?? ''}',
              status: '${d.data()['status'] ?? ''}',
              reach: (d.data()['reach'] as num?)?.toInt() ?? 0,
              at: _time(d.data()['at']),
            ),
        ];
      });
}
