import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_less/src/cloud/cloud_models.dart';
import 'package:scroll_less/src/cloud/firebase_backend.dart';

/// The app, the Firestore rules and the Cloud Function are three files in three languages. These
/// checks fail when one of them changes without the others (the rules themselves are tested in
/// functions/test/rules.test.js on the emulator).
void main() {
  final rules = File('firestore.rules').readAsStringSync();
  final lib = File('functions/lib.js').readAsStringSync();
  final index = File('functions/index.js').readAsStringSync();
  final backend = File('lib/src/cloud/firebase_backend.dart').readAsStringSync();

  /// The quoted names in the first `hasOnly([...])` after [anchor].
  Set<String> allowed(String anchor) {
    final from = rules.indexOf(anchor);
    expect(from, isNonNegative, reason: '$anchor not found in firestore.rules');
    final list = RegExp(r"hasOnly\(\[([^\]]*)\]\)").firstMatch(rules.substring(from))!.group(1)!;
    return RegExp(r"'([^']+)'").allMatches(list).map((m) => m.group(1)!).toSet();
  }

  test('an install record is exactly what the rules accept, and nothing about usage', () {
    const report = InstallReport(version: '1.3.0', build: 6, language: 'en', announcements: false);
    final fields = allowed('function installShape()');
    expect(fields, {...report.toFields().keys, 'firstSeen', 'lastSeen'});
    for (final word in ['reel', 'short', 'minute', 'duration', 'package', 'app', 'count', 'time', 'device', 'token']) {
      expect(fields.where((f) => f.toLowerCase().contains(word)), isEmpty, reason: 'installs must not hold "$word"');
    }
  });

  test('feedback is written with the fields the rules accept', () {
    final fields = allowed('match /feedback/{id}');
    for (final field in fields) {
      expect(backend, contains("'$field':"), reason: 'feedback field $field is never written by the app');
    }
    for (final kind in FeedbackKind.values) {
      expect(rules, contains("'${kind.name}'"));
    }
    for (final status in feedbackStatuses) {
      expect(rules, contains("'$status'"));
    }
  });

  test('remote settings are written with the fields the rules accept', () {
    const settings = RemoteSettings(minBuild: 1, latestBuild: 2, notice: Notice(id: 'n', title: 't', body: 'b', link: 'https://example.com'));
    expect(allowed('match /config/app'), {...settings.toMap().keys, 'updated'});
    expect(allowed('function noticeShape(n)'), settings.notice!.toMap().keys.toSet());
  });

  test('the app and the function agree on topics, region and function name', () {
    expect(lib, contains("const TOPIC = '$announcementsTopic'"));
    expect(lib, contains("const TEST_TOPIC = '$ownerTestTopic'"));
    expect(index, contains("region: '$functionsRegion'"));
    expect(index, contains('exports.sendPush'));
    expect(backend, contains("httpsCallable('sendPush')"));
  });

  test('the function and the manifest agree on the notification channel and icon', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activity = File('android/app/src/main/kotlin/dev/chandra/scroll_less/MainActivity.kt').readAsStringSync();
    final channel = RegExp(r"const CHANNEL = '([^']+)'").firstMatch(lib)!.group(1)!;
    expect(activity, contains('ANNOUNCEMENTS_CHANNEL = "$channel"'));
    expect(manifest, contains('android:value="$channel"'));
    expect(lib, contains("icon: 'ic_notification'"));
    expect(File('android/app/src/main/res/drawable/ic_notification.xml').existsSync(), isTrue);
    // Announcements are opt-in: nothing registers with Firebase Cloud Messaging by itself.
    expect(manifest, contains('firebase_messaging_auto_init_enabled'));
    expect(RegExp(r'firebase_messaging_auto_init_enabled"\s+android:value="false"').hasMatch(manifest), isTrue);
  });

  test('only the admin gate decides who is an admin, in the rules and in the function', () {
    expect(rules, contains("request.auth.token.get('admin', false) == true"));
    expect(rules, contains(r'exists(/databases/$(database)/documents/admins/$(request.auth.uid))'));
    expect(RegExp(r'match /admins/\{uid\} \{[^}]*allow write: if false;').hasMatch(rules), isTrue);
    expect(index, contains("if (!(await isAdmin(request.auth))) throw new HttpsError('permission-denied'"));
  });
}
