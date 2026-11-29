import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// Contract v0.18.189 (`contract.json#biometricSignIn`; owner 2026-11-29
/// "Build now", "SMS only the first time to sign in. After Face ID is
/// registered, no SMS is needed again. Otherwise (without Face ID) it asks
/// for SMS again."): Face ID / Touch ID / Android biometrics for a rider who
/// already has an account.
///
/// After an SMS sign-in the phone may keep a single-use token from the
/// server behind the phone's biometrics (Keychain `biometryCurrentSet` /
/// Keystore with strong biometrics, [BiometricVault]). On the next open the
/// phone's own scan unlocks it and `POST /auth/biometric/refresh` answers a
/// new session and the next token: no SMS. Nothing biometric leaves the
/// phone: the OS compares the face or finger and only unlocks the token.
class BiometricSignIn {
  BiometricSignIn({
    required ApiClient api,
    required BiometricDevice device,
    required BiometricVault vault,
    required BiometricPrefs prefs,
    required Future<String?> Function() accessToken,
    TargetPlatform? platform,
    bool? web,
  }) : _api = api,
       _device = device,
       _vault = vault,
       _prefs = prefs,
       _accessToken = accessToken,
       _platform = platform ?? defaultTargetPlatform,
       _web = web ?? kIsWeb;

  /// The app's one instance (set in `main.dart` on a live build); null in
  /// the demo, on the web and in tests that do not need it.
  static BiometricSignIn? instance;

  static const enrollPath = '/api/v1/auth/biometric/enroll';
  static const refreshPath = '/api/v1/auth/biometric/refresh';
  static const revokePath = '/api/v1/auth/biometric/revoke';

  /// `contract.json#biometricSignIn.apps.offersMax`: the opt-in sheet shows
  /// at most this many times per phone, each after an SMS sign-in.
  static const offersMax = 2;

  static const _deviceIdKey = 'movera_bio_device_id';
  static const _onKey = 'movera_bio_on';
  static const _offersKey = 'movera_bio_offers';
  static const _subjectKey = 'movera_bio_subject';

  final ApiClient _api;
  final BiometricDevice _device;
  final BiometricVault _vault;
  final BiometricPrefs _prefs;
  final Future<String?> Function() _accessToken;
  final TargetPlatform _platform;
  final bool _web;

  bool get _mobile =>
      !_web &&
      (_platform == TargetPlatform.iOS || _platform == TargetPlatform.android);

  /// The phone's method (Face ID, Touch ID, fingerprint, face unlock), or
  /// null when it has none enrolled, or on the web.
  Future<BiometricMethod?> method() async {
    if (!_mobile) return null;
    try {
      return await _device.method(ios: _platform == TargetPlatform.iOS);
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometrics check failed: ${error.runtimeType}'},
      );
      return null;
    }
  }

  /// True while this phone keeps a token (the switch shows on).
  Future<bool> isOn() async => _mobile && await _prefs.read(_onKey) == '1';

  /// After an SMS sign-in: offer the sheet? Not on the web, not without
  /// biometrics, not when it is on, and at most [offersMax] times.
  Future<bool> shouldOffer() async {
    if (!_mobile || await isOn()) return false;
    final offers = int.tryParse(await _prefs.read(_offersKey) ?? '') ?? 0;
    if (offers >= offersMax) return false;
    return await method() != null;
  }

  /// After an SMS sign-in: a token kept for ANOTHER account on this phone
  /// (a shared phone) is forgotten, so Face ID never opens someone else's
  /// account. The same account keeps it.
  Future<void> afterSmsSignIn() async {
    if (!await isOn()) return;
    final mine = subjectOf(await _accessToken());
    if (mine == null || await _prefs.read(_subjectKey) != mine) await forget();
  }

  /// The person id (`sub`) in an access token; null when it cannot be read.
  static String? subjectOf(String? token) {
    try {
      final part = token!.split('.')[1];
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(part))),
      );
      final sub = claims is Map ? claims['sub'] : null;
      return sub is String && sub.isNotEmpty ? sub : null;
    } catch (_) {
      return null;
    }
  }

  /// The sheet was shown (Ja or Inte nu): one of the [offersMax] offers.
  Future<void> offered() async {
    final offers = int.tryParse(await _prefs.read(_offersKey) ?? '') ?? 0;
    await _prefs.write(_offersKey, '${offers + 1}');
  }

  /// Ja (or the switch on): the phone's scan, then `POST /auth/biometric/enroll`
  /// with the session just opened, then the token behind biometrics. False
  /// when the scan was cancelled or failed, the country has it off, or the
  /// phone could not keep the token (nothing stays on then).
  Future<bool> enable({required String reason}) async {
    final method = await this.method();
    if (method == null) return false;
    // iOS: the Keychain write does not ask, so the person confirms first.
    // Android: the Keystore write itself shows the prompt.
    if (_platform == TargetPlatform.iOS) {
      try {
        if (!await _device.confirm(reason)) return false;
      } catch (error) {
        AppLog.warning(
          'auth.biometric',
          extra: {'detail': 'biometrics confirm failed: ${error.runtimeType}'},
        );
        return false;
      }
    }
    final deviceId = await _deviceId();
    final Map<String, dynamic> made;
    try {
      made = await _api.post(
        enrollPath,
        body: {
          'deviceId': deviceId,
          'platform': _platform == TargetPlatform.iOS ? 'ios' : 'android',
          'kind': method.kind,
        },
      );
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometric enrol refused: ${_why(error)}'},
      );
      return false;
    }
    final token = made['biometricToken'];
    if (token is! String || token.isEmpty) return false;
    try {
      await _vault.write(token, reason: reason);
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometric token not kept: ${error.runtimeType}'},
      );
      unawaited(_revokeOnServer(deviceId));
      return false;
    }
    await _prefs.write(_onKey, '1');
    await _prefs.write(_subjectKey, subjectOf(await _accessToken()));
    return true;
  }

  /// The app opens with no session (or the session ended by itself): the
  /// phone's scan unlocks the token, then a new session. [save] keeps the
  /// session the way an SMS sign-in does (`AuthRepository`).
  Future<BiometricUnlock> unlock({
    required String reason,
    required Future<Object> Function(Map<String, dynamic> session) save,
  }) async {
    if (!await isOn()) return const BiometricUnlock.off();
    final String? token;
    try {
      token = await _vault.read(reason: reason);
    } on BiometricCancelled {
      return const BiometricUnlock.cancelled();
    } on BiometricKeyChanged {
      await forget();
      return const BiometricUnlock.changed();
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometric unlock failed: ${error.runtimeType}'},
      );
      return const BiometricUnlock.cancelled();
    }
    if (token == null || token.isEmpty) {
      await forget();
      return const BiometricUnlock.changed();
    }
    final Map<String, dynamic> answer;
    try {
      answer = await _api.post(
        refreshPath,
        body: {'deviceId': await _deviceId(), 'biometricToken': token},
      );
    } on ApiError catch (error) {
      final status = error.statusCode ?? 0;
      if (status >= 400 && status < 500) {
        // Any refusal is final for this token (contract biometricSignIn.refresh).
        await forget();
        return BiometricUnlock.refused(error.reason ?? error.code);
      }
      return const BiometricUnlock.offline();
    } catch (_) {
      return const BiometricUnlock.offline();
    }
    final next = answer['biometricToken'];
    final result = await save(answer);
    if (next is String && next.isNotEmpty) {
      try {
        await _vault.write(next, reason: reason);
      } catch (error) {
        // The session is open; the next open asks for SMS.
        AppLog.warning(
          'auth.biometric',
          extra: {
            'detail': 'next biometric token not kept: ${error.runtimeType}',
          },
        );
        await forget();
      }
    }
    return BiometricUnlock.ok(result);
  }

  /// The switch off: the server forgets this phone, then the token goes.
  Future<void> disable() async {
    final deviceId = await _prefs.read(_deviceIdKey);
    await forget();
    if (deviceId != null) await _revokeOnServer(deviceId);
  }

  /// This phone only (sign-out: the server already revoked it; a refusal).
  Future<void> forget() async {
    await _prefs.write(_onKey, null);
    await _prefs.write(_subjectKey, null);
    try {
      await _vault.delete();
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometric token not deleted: ${error.runtimeType}'},
      );
    }
  }

  Future<void> _revokeOnServer(String deviceId) async {
    try {
      await _api.post(revokePath, body: {'deviceId': deviceId});
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'biometric revoke not confirmed: ${_why(error)}'},
      );
    }
  }

  Future<String> _deviceId() async {
    final kept = await _prefs.read(_deviceIdKey);
    if (kept != null && RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(kept)) {
      return kept;
    }
    final random = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final id =
        'rdr-${List.generate(32, (_) => chars[random.nextInt(chars.length)]).join()}';
    await _prefs.write(_deviceIdKey, id);
    return id;
  }

  static String _why(Object error) => error is ApiError
      ? '${error.code} ${error.reason ?? ''}'
      : '${error.runtimeType}';
}

/// What the phone offers (`contract.json#biometricSignIn.methodNames`).
enum BiometricMethod {
  faceId('face'),
  touchId('fingerprint'),
  fingerprint('fingerprint'),
  faceUnlock('face'),
  biometrics('unknown');

  const BiometricMethod(this.kind);

  /// `BiometricEnrollRequest.kind`.
  final String kind;

  bool get isFace => this == faceId || this == faceUnlock;
}

/// The outcome of [BiometricSignIn.unlock].
class BiometricUnlock {
  const BiometricUnlock.ok(Object this.session)
    : state = BiometricUnlockState.ok,
      reason = null;
  const BiometricUnlock.off()
    : state = BiometricUnlockState.off,
      session = null,
      reason = null;
  const BiometricUnlock.cancelled()
    : state = BiometricUnlockState.cancelled,
      session = null,
      reason = null;
  const BiometricUnlock.changed()
    : state = BiometricUnlockState.changed,
      session = null,
      reason = null;
  const BiometricUnlock.refused(String this.reason)
    : state = BiometricUnlockState.refused,
      session = null;
  const BiometricUnlock.offline()
    : state = BiometricUnlockState.offline,
      session = null,
      reason = null;

  final BiometricUnlockState state;

  /// The saved session (`OtpVerifyResult`) on [BiometricUnlockState.ok].
  final Object? session;

  /// The server's 4xx reason on [BiometricUnlockState.refused].
  final String? reason;
}

enum BiometricUnlockState {
  /// Signed in, no SMS.
  ok,

  /// No token on this phone: the SMS sign-in.
  off,

  /// The scan failed or the person cancelled: Försök igen / Logga in med SMS.
  cancelled,

  /// The phone's biometrics changed or were removed: SMS once.
  changed,

  /// The server refused the token (revoked, expired, turned off, blocked): SMS.
  refused,

  /// No answer from the server: Försök igen / Logga in med SMS.
  offline,
}

/// The phone's biometrics (local_auth): which method, and a confirm scan.
abstract class BiometricDevice {
  Future<BiometricMethod?> method({required bool ios});
  Future<bool> confirm(String reason);
}

/// The token behind biometrics. [read] shows the phone's own scan.
abstract class BiometricVault {
  Future<void> write(String token, {required String reason});

  /// Throws [BiometricCancelled] (cancel, failed scan) or
  /// [BiometricKeyChanged] (a new or removed face / finger: the key is gone).
  Future<String?> read({required String reason});
  Future<void> delete();
}

/// Plain secure storage for the device id, the switch and the offers count.
abstract class BiometricPrefs {
  Future<String?> read(String key);

  /// Null deletes it.
  Future<void> write(String key, String? value);
}

class BiometricCancelled implements Exception {
  const BiometricCancelled();
}

class BiometricKeyChanged implements Exception {
  const BiometricKeyChanged();
}
