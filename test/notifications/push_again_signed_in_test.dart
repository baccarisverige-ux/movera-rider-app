// The second try of a push registration belongs to the rider who is signed
// in, and is not owed once another registration did it.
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
    gate = PushPermissionGate(
      push: phone.service,
      enabled: true,
      signedIn: () async => await phone.tokens.readAccess() != null,
    );
  });

  test('signed out before the app comes back: nothing is asked or '
      'registered', () async {
    phone.down.add(pushConfigPath);
    await gate.registerIfConsented(logEvent: 'test');
    final reads = phone.reads;
    await phone.tokens.clear();
    phone.down.clear();
    await PushPhone.resume();
    expect(phone.reads, reads);
    expect(phone.registered, isEmpty);
  });

  test('a new sign-in registered meanwhile: coming back does not do it '
      'again', () async {
    phone.down.add(pushConfigPath);
    await gate.registerIfConsented(logEvent: 'test');
    phone.down.clear();
    await gate.registerIfConsented(logEvent: 'test');
    expect(phone.registered, ['fcm-1']);
    await PushPhone.resume();
    expect(phone.registered, ['fcm-1']);
  });

  test('still signed in: registered', () async {
    phone.down.add(pushConfigPath);
    await gate.registerIfConsented(logEvent: 'test');
    phone.down.clear();
    await PushPhone.resume();
    expect(phone.registered, ['fcm-1']);
  });
}
