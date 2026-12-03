import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// The error paths of the Face ID storage (lib/core coverage floor): the iOS Keychain vault, the Android vault channel
/// and the prefs, each with a store or a channel that fails.
class _Store extends Fake implements FlutterSecureStorage {
  _Store({this.fail});
  final Object? fail;
  final values = <String, String>{};
  final calls = <String>[];
  Never _throw() => throw fail!;
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('read');
    if (fail != null) _throw();
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('write');
    if (fail != null) _throw();
    values[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('delete');
    if (fail != null) _throw();
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('movera/biometric_vault');
  setUp(() => L10n.use('sv'));
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  void answer(Object? Function(MethodCall call) reply) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => reply(call));

  test(
    'iOS vault: write, read and delete; a refused read is a cancel, a lost item a changed key',
    () async {
      final store = _Store();
      final vault = SecureBiometricVault(storage: store);
      await vault.write('bt_1', reason: 'x');
      expect(await vault.read(reason: 'x'), 'bt_1');
      await vault.delete();
      expect(await vault.read(reason: 'x'), isNull);
      final refused = SecureBiometricVault(
        storage: _Store(fail: PlatformException(code: '-128')),
      );
      await expectLater(
        refused.read(reason: 'x'),
        throwsA(isA<BiometricCancelled>()),
      );
      final lost = SecureBiometricVault(
        storage: _Store(fail: PlatformException(code: '-25300')),
      );
      await expectLater(
        lost.read(reason: 'x'),
        throwsA(isA<BiometricKeyChanged>()),
      );
    },
  );

  test(
    'Android vault: a failing or missing channel never throws on delete, dropLegacy or the enrol scan',
    () async {
      answer((_) => throw PlatformException(code: 'failed'));
      await AndroidKeystoreVault().delete();
      await AndroidKeystoreVault.dropLegacy();
      expect(await AndroidKeystoreVault().confirmStrong('x'), isFalse);
      answer((_) => throw MissingPluginException());
      await AndroidKeystoreVault().delete();
      await AndroidKeystoreVault.dropLegacy();
      expect(await AndroidKeystoreVault().confirmStrong('x'), isFalse);
      answer((_) => null);
      expect(
        await AndroidKeystoreVault().confirmStrong('x'),
        isFalse,
        reason: 'no answer is no',
      );
    },
  );

  test(
    'prefs: write, read, delete with null; a failing store reads as missing and loses the write quietly',
    () async {
      final store = _Store();
      final prefs = SecureBiometricPrefs(store);
      await prefs.write('k', 'v');
      expect(await prefs.read('k'), 'v');
      expect(await prefs.readOrThrow('k'), 'v');
      await prefs.write('k', null);
      expect(await prefs.read('k'), isNull);
      expect(store.calls, containsAll(['write', 'read', 'delete']));
      final broken = SecureBiometricPrefs(_Store(fail: StateError('store')));
      expect(await broken.read('k'), isNull);
      await broken.write('k', 'v');
      await broken.write('k', null);
      await expectLater(broken.readOrThrow('k'), throwsA(isA<StateError>()));
    },
  );

  test(
    'the logged failure paths: no method, a failing scan, a refused enrol, a token not kept, a failing read, a failing revoke',
    () async {
      final a = World()..device.methodError = StateError('sensor');
      expect(await a.bio.method(), isNull);
      final b = World()..device.confirmError = StateError('scan');
      expect(await b.bio.enable(reason: 'x'), isFalse);
      final c = World()..enrollStatus = 500;
      expect(await c.bio.enable(reason: 'x'), isFalse);
      final d = World()..vault.writeError = Exception('keychain');
      expect(await d.bio.enable(reason: 'x'), isFalse);
      final e = World();
      expect(await e.bio.enable(reason: 'x'), isTrue);
      e.vault.readError = Exception('keychain');
      expect(
        (await e.bio.unlock(reason: 'x', save: (_) async => 'ok')).state,
        BiometricUnlockState.cancelled,
      );
      final f = World();
      expect(await f.bio.enable(reason: 'x'), isTrue);
      f.revokeStatus = 500;
      await f.bio.disable();
      expect(
        await f.bio.isOn(),
        isFalse,
        reason: 'off on the phone even when the server fails',
      );
    },
  );
}
