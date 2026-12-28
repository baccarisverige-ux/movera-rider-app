import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android manifest checks (AUDIT-R11).
void main() {
  String manifest() =>
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  test('D3 (R11-6): a push tap opens the app', () {
    // movera-server src/push/fcm.ts sends every Android notification with
    // click_action FLUTTER_NOTIFICATION_CLICK; Android opens only an
    // activity with that action in an intent filter, else the tap does
    // nothing.
    final xml = manifest();
    final filter = RegExp(
      r'<intent-filter>\s*<action\s+android:name="FLUTTER_NOTIFICATION_CLICK"\s*/>\s*'
      r'<category\s+android:name="android.intent.category.DEFAULT"\s*/>\s*'
      r'</intent-filter>',
    );
    expect(filter.hasMatch(xml), isTrue);
  });

  test('D4 (R11-25): no app data in Android backups (like the Driver)', () {
    final xml = manifest();
    expect(xml, contains('android:allowBackup="false"'));
    expect(xml, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      xml,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    for (final name in ['backup_rules', 'data_extraction_rules']) {
      final rules = File(
        'android/app/src/main/res/xml/$name.xml',
      ).readAsStringSync();
      for (final domain in ['sharedpref', 'database', 'file', 'root']) {
        expect(rules, contains('<exclude domain="$domain" path="." />'));
      }
    }
  });

  test('the place goes on with the phone locked while the driver comes: the '
      'location service, its wake lock and its icon; no background '
      'permission', () {
    final xml = manifest();
    for (final name in [
      'FOREGROUND_SERVICE',
      'FOREGROUND_SERVICE_LOCATION',
      'WAKE_LOCK',
      'POST_NOTIFICATIONS',
    ]) {
      expect(xml, contains('"android.permission.$name"'));
    }
    expect(xml, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
    expect(
      File('android/app/src/main/res/drawable/ic_stat_share.xml').existsSync(),
      isTrue,
    );
  });
}
