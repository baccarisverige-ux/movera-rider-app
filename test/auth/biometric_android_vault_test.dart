import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Fable review 2026-12-02 (A1, A3), written before the code: on Android the
/// token sits behind a Keystore key that needs a scan for EVERY use (the app's
/// own channel `movera/biometric_vault`, BiometricVault.kt); deleting it needs
/// no prompt; the old flutter_secure_storage token is dropped once (SMS again).
/// S5 (decision): enrol needs the system scan at enrol time.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('movera/biometric_vault');
  final calls = <MethodCall>[];
  Object? Function(MethodCall call)? answer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
    calls.clear();
    answer = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return answer?.call(call);
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'every read goes through the channel (a scan each time), with the prompt texts',
    () async {
      answer = (_) => 'bt_1';
      final vault = AndroidKeystoreVault();
      expect(await vault.read(reason: 'Logga in på Movera'), 'bt_1');
      expect(await vault.read(reason: 'Logga in på Movera'), 'bt_1');
      expect(
        calls.where((c) => c.method == 'read').length,
        2,
        reason: 'nothing cached',
      );
      expect(calls.first.arguments, {
        'title': 'Logga in på Movera',
        'cancel': 'Avbryt',
      });
    },
  );

  test(
    'errors: cancelled / lockout / failed stay; changed is a new key',
    () async {
      final vault = AndroidKeystoreVault();
      for (final code in ['cancelled', 'lockout', 'failed']) {
        answer = (_) => throw PlatformException(code: code);
        await expectLater(
          vault.read(reason: 'x'),
          throwsA(isA<BiometricCancelled>()),
          reason: code,
        );
      }
      answer = (_) => throw PlatformException(code: 'changed');
      await expectLater(
        vault.read(reason: 'x'),
        throwsA(isA<BiometricKeyChanged>()),
      );
    },
  );

  // Fable round 2 (B2): a key pair. Sealing uses the public key (no scan): a new key at enrol ('enrol'), the same key
  // for the next token after a sign-in ('write'); only 'read' opens the prompt.
  test(
    'B2: enrol makes a new key pair and seals; the next token is sealed with no prompt',
    () async {
      final vault = AndroidKeystoreVault();
      await vault.write('bt_2', reason: 'x', newKey: true);
      await vault.write('bt_3', reason: 'x');
      expect(calls.map((c) => c.method), ['enrol', 'write']);
      expect(calls.last.arguments, {'token': 'bt_3'});
      answer = (_) => throw PlatformException(code: 'changed');
      await expectLater(
        vault.write('bt_4', reason: 'x'),
        throwsA(isA<BiometricKeyChanged>()),
      );
    },
  );

  test('A3: delete is one plain call, with no prompt', () async {
    await AndroidKeystoreVault().delete();
    expect(calls.map((c) => c.method), ['delete']);
  });

  test('the old token is dropped once: Face ID off, SMS next time', () async {
    final w = World();
    await w.bio.enable(reason: 'x');
    expect(await w.bio.isOn(), isTrue);
    await w.bio.migrateVault(dropLegacy: AndroidKeystoreVault.dropLegacy);
    expect(await w.bio.isOn(), isFalse);
    expect(calls.map((c) => c.method), contains('dropLegacy'));
    calls.clear();
    await w.bio.enable(reason: 'x');
    await w.bio.migrateVault(dropLegacy: AndroidKeystoreVault.dropLegacy);
    expect(await w.bio.isOn(), isTrue, reason: 'once only');
    expect(calls, isEmpty);
  });

  test(
    'S5: on Android the enrol needs the system scan first; then one sealing call, no prompt',
    () async {
      final w = World();
      final android = BiometricSignIn(
        api: w.api,
        device: w.device,
        vault: AndroidKeystoreVault(),
        prefs: w.prefs,
        accessToken: w.tokens.readAccess,
        platform: TargetPlatform.android,
        web: false,
      );
      // Fable round 3 (item 23): the strong-only system prompt of the app's own
      // channel BEFORE the enrol call (not local_auth); sealing needs no scan.
      answer = (call) => call.method == 'confirm' ? false : null;
      expect(await android.enable(reason: 'x'), isFalse);
      expect(
        w.calls,
        isNot(contains('/api/v1/auth/biometric/enroll')),
        reason: 'a cancelled scan enrols nothing',
      );
      calls.clear();
      answer = (call) => call.method == 'confirm' ? true : null;
      expect(await android.enable(reason: 'x'), isTrue);
      expect(w.device.confirms, 0);
      expect(calls.map((c) => c.method), ['confirm', 'enrol']);
    },
  );
}
