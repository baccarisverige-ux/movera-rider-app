import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract v0.18.189 (`contract.json#biometricSignIn.apps.storage`): the
/// phone side of [BiometricSignIn] on iOS and Android.

/// local_auth: the method the phone has enrolled, and a confirm scan.
class LocalAuthDevice implements BiometricDevice {
  LocalAuthDevice([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<BiometricMethod?> method({required bool ios}) async {
    if (!await _auth.isDeviceSupported() || !await _auth.canCheckBiometrics) {
      return null;
    }
    final types = await _auth.getAvailableBiometrics();
    if (types.isEmpty) return null;
    if (ios) {
      if (types.contains(BiometricType.face)) return BiometricMethod.faceId;
      if (types.contains(BiometricType.fingerprint)) {
        return BiometricMethod.touchId;
      }
      return BiometricMethod.biometrics;
    }
    final face = types.contains(BiometricType.face);
    final finger = types.contains(BiometricType.fingerprint);
    if (face && !finger) return BiometricMethod.faceUnlock;
    if (finger && !face) return BiometricMethod.fingerprint;
    // Android often answers only "strong" / "weak": one name for all.
    return types.contains(BiometricType.strong) || face || finger
        ? BiometricMethod.biometrics
        : null;
  }

  @override
  Future<bool> confirm(String reason) => _auth.authenticate(
    localizedReason: reason,
    options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
  );
}

/// iOS only (Android uses [AndroidKeystoreVault]): the token in the Keychain
/// behind `biometryCurrentSet`, this device only, never synced (a new face or
/// finger ends it).
class SecureBiometricVault implements BiometricVault {
  SecureBiometricVault({FlutterSecureStorage? storage}) : _storage = storage;

  static const _key = 'movera_rider_bio_token';
  final FlutterSecureStorage? _storage;

  FlutterSecureStorage _gated(String reason) =>
      _storage ??
      FlutterSecureStorage(
        iOptions: const IOSOptions(
          accessibility: KeychainAccessibility.passcode,
          synchronizable: false,
          accessControlFlags: [AccessControlFlag.biometryCurrentSet],
        ),
      );

  @override
  Future<void> write(
    String token, {
    required String reason,
    bool newKey = false,
  }) => _guard(() async {
    // Fable round 3 (A-B1): replacing a biometryCurrentSet item would ask for
    // a 2nd scan; deleting it and adding the new one never asks.
    final store = _gated(reason);
    await store.delete(key: _key);
    await store.write(key: _key, value: token);
  });

  @override
  Future<String?> read({required String reason}) =>
      _guard(() => _gated(reason).read(key: _key));

  @override
  Future<void> delete() => _gated('').delete(key: _key);

  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PlatformException catch (error) {
      throw classify(error);
    }
  }

  /// iOS: -128 user cancel and -25293 a failed scan or a lockout (Fable
  /// review 2026-12-02, A2: the token stays; stay on the screen); -25300 the
  /// item cannot be used any more (biometryCurrentSet after a new face or
  /// finger); Android: a cancelled prompt, KeyPermanentlyInvalidatedException
  /// after a new enrolment.
  static Exception classify(PlatformException error) {
    final text = '${error.code} ${error.message ?? ''} ${error.details ?? ''}'
        .toLowerCase();
    if (text.contains('invalidated') ||
        text.contains('-25300') ||
        text.contains('not found')) {
      return const BiometricKeyChanged();
    }
    return const BiometricCancelled();
  }
}

/// Fable review 2026-12-02 (A1, A3; `contract.json#biometricSignIn.apps.storage`):
/// Android keeps the token behind the app's own Keystore RSA key pair
/// (android/.../BiometricVault.kt; Fable rounds 2-4): the private key decrypts
/// only, needs strong biometrics for EVERY use (timeout 0), is invalidated by
/// a new enrolment, StrongBox when present (else the TEE). Sealing uses the
/// public key and never asks; opening shows the system BiometricPrompt with a
/// CryptoObject: one scan per sign-in, nothing cached. [delete] needs no
/// prompt (deleteEntry + file delete).
class AndroidKeystoreVault implements BiometricVault, BiometricStrongConfirm {
  static const channel = MethodChannel('movera/biometric_vault');

  Map<String, String> _texts(String reason) => {
    'title': reason,
    'cancel': L10n.current.bioSigningInCancel,
  };

  /// Fable round 2 (B2): sealing uses the key pair's PUBLIC key, so it never
  /// shows a prompt: 'enrol' makes a new key pair first (the old one goes
  /// only after the new token is sealed), 'write' reuses the current one.
  @override
  Future<void> write(
    String token, {
    required String reason,
    bool newKey = false,
  }) => _call(
    () => channel.invokeMethod<void>(newKey ? 'enrol' : 'write', {
      'token': token,
    }),
  );

  @override
  Future<String?> read({required String reason}) =>
      _call(() => channel.invokeMethod<String>('read', _texts(reason)));

  /// The scan at enrol time: the system prompt with strong biometrics only.
  @override
  Future<bool> confirmStrong(String reason) async {
    try {
      return await channel.invokeMethod<bool>('confirm', _texts(reason)) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> delete() async {
    try {
      await channel.invokeMethod<void>('delete');
    } on PlatformException {
      // Nothing kept to delete.
    } on MissingPluginException {
      // Not an Android build.
    }
  }

  /// The old flutter_secure_storage token (before A1); no live users yet.
  static Future<void> dropLegacy() async {
    try {
      await channel.invokeMethod<void>('dropLegacy');
    } on PlatformException {
      // Nothing to drop.
    } on MissingPluginException {
      // Not an Android build.
    }
  }

  static Future<T> _call<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PlatformException catch (error) {
      // lockout and a failed scan stay on the screen with the token (as A2).
      // Fable round 3 (item 24): lockout and broken hardware are said.
      throw switch (error.code) {
        'changed' => const BiometricKeyChanged(),
        'lockout' => const BiometricCancelled('lockout'),
        'unavailable' => const BiometricCancelled('unavailable'),
        // Fable round 4: any other vault error is said too (not a silent stay).
        'failed' => const BiometricCancelled('failed'),
        _ => const BiometricCancelled(),
      };
    }
  }
}

/// The device id, the switch and the offers count (not behind biometrics).
class SecureBiometricPrefs implements BiometricPrefs {
  SecureBiometricPrefs([FlutterSecureStorage? storage])
    // Fable round 4 (R-B1): the app's options (resetOnError off), so a plugin
    // error never wipes the session or the ride PIN.
    : _storage =
          storage ??
          const FlutterSecureStorage(aOptions: SecureTokenStore.androidOptions);

  final FlutterSecureStorage _storage;

  /// The storage in use (tests check its options).
  FlutterSecureStorage get storage => _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readOrThrow(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {
      // Not kept: the next open asks for SMS, as without Face ID.
    }
  }
}
