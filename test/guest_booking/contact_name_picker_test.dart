// Guest booking R5 (owner 2026-12-06, Option 1): the phone's own contact
// picker over the app's own channel (no plugin), name only, no contacts
// permission on either platform.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/guest_booking/data/contact_name_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(ContactNamePicker.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  void answer(Object? Function(MethodCall) reply) =>
      messenger.setMockMethodCallHandler(channel, (c) async => reply(c));

  test('iOS: given + family name', () async {
    answer((c) => {'givenName': 'Ali', 'familyName': 'Omar'});
    final picked = await const ContactNamePicker().pick();
    expect((picked!.first, picked.last), ('Ali', 'Omar'));
  });

  test('Android: DISPLAY_NAME split at the first space', () async {
    answer((c) => {'displayName': 'Åsa Lindqvist Berg'});
    final picked = await const ContactNamePicker().pick();
    expect((picked!.first, picked.last), ('Åsa', 'Lindqvist Berg'));
  });

  test('cancelled or empty: null', () async {
    answer((c) => null);
    expect(await const ContactNamePicker().pick(), isNull);
    answer((c) => {'displayName': '  '});
    expect(await const ContactNamePicker().pick(), isNull);
  });

  test('no picker on the phone (no handler / error): null, no crash', () async {
    expect(await const ContactNamePicker().pick(), isNull);
    answer((c) => throw PlatformException(code: 'x'));
    expect(await const ContactNamePicker().pick(), isNull);
  });

  test('the card shows only on iOS and Android, never on web', () {
    expect(ContactNamePicker.shownOn(isWeb: true, platform: 'ios'), isFalse);
    expect(ContactNamePicker.shownOn(isWeb: false, platform: 'ios'), isTrue);
    expect(
      ContactNamePicker.shownOn(isWeb: false, platform: 'android'),
      isTrue,
    );
    expect(ContactNamePicker.shownOn(isWeb: false, platform: 'linux'), isFalse);
  });

  test('Android manifest: no contacts permission', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, isNot(contains('READ_CONTACTS')));
    expect(manifest, isNot(contains('WRITE_CONTACTS')));
    final kotlin = File(
      'android/app/src/main/kotlin/com/movera/rider/ContactNamePicker.kt',
    ).readAsStringSync();
    expect(kotlin, contains('ACTION_PICK'));
    expect(kotlin, contains('DISPLAY_NAME'));
  });

  test('iOS Info.plist: no contacts usage text', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('NSContactsUsageDescription')));
    final swift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(swift, contains('CNContactPickerViewController'));
    expect(swift, isNot(contains('requestAccess')));
  });
}
