// A push registration that got no answer at start or sign-in is done again
// when the app comes back to the front. A no stays a no.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_again_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PushPhone phone;
  late PushPermissionGate gate;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      PushPermissionGate.storageKey: PushConsent.accepted.name,
    });
    phone = PushPhone();
    gate = PushPermissionGate(push: phone.service, enabled: true);
  });

  Future<void> start() => gate.registerIfConsented(logEvent: 'test');

  for (final (name, path) in [
    ('no network at the first set-up', pushConfigPath),
    ('the settings came, the registration did not arrive', pushDevicesPath),
  ]) {
    test('P1 $name, then the app comes back with network: the phone is '
        'registered, once', () async {
      phone.down.add(path);
      await start();
      expect(phone.registered, isEmpty);
      phone.down.clear();
      await PushPhone.resume();
      expect(phone.registered, ['fcm-1']);
      await PushPhone.resume();
      expect(phone.registered, ['fcm-1']);
    });
  }

  test('still no network at the second try: once more the next '
      'time', () async {
    phone.down.add(pushConfigPath);
    await start();
    await PushPhone.resume();
    expect(phone.registered, isEmpty);
    phone.down.clear();
    await PushPhone.resume();
    expect(phone.registered, ['fcm-1']);
  });

  test('"Turn on notifications" without network: done when the app comes '
      'back', () async {
    SharedPreferences.setMockInitialValues({});
    phone.down.add(pushConfigPath);
    expect(await gate.accept(), PushOptInResult.failed);
    phone.down.clear();
    await PushPhone.resume();
    expect(phone.registered, ['fcm-1']);
  });

  test('the phone said no: not asked again', () async {
    phone.deny();
    await start();
    final reads = phone.reads;
    await PushPhone.resume();
    expect(phone.reads, reads);
    expect(await gate.consent(), PushConsent.blockedBySystem);
  });

  test('push is off on the server: not asked again', () async {
    phone.off = true;
    await start();
    final reads = phone.reads;
    await PushPhone.resume();
    expect(phone.reads, reads);
  });

  test('the server refused the phone: not asked again', () async {
    phone.refused = true;
    await start();
    final reads = phone.reads;
    await PushPhone.resume();
    expect(phone.reads, reads);
  });

  test('a rider who did not accept the explanation: nothing', () async {
    SharedPreferences.setMockInitialValues({});
    await start();
    await PushPhone.resume();
    expect(phone.reads, 0);
  });
}
