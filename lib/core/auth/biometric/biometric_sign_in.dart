import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/auth/limited_session.dart';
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
    DateTime Function()? now,
    Future<String?> Function()? currentPhone,
  }) : _api = api,
       _device = device,
       _vault = vault,
       _prefs = prefs,
       _accessToken = accessToken,
       _platform = platform ?? defaultTargetPlatform,
       _web = web ?? kIsWeb,
       _now = now ?? DateTime.now,
       _currentPhone = currentPhone;

  /// The app's one instance (set in `main.dart` on a live build); null in
  /// the demo, on the web and in tests that do not need it.
  static BiometricSignIn? instance;

  static const enrollPath = '/api/v1/auth/biometric/enroll';
  static const refreshPath = '/api/v1/auth/biometric/refresh';
  static const revokePath = '/api/v1/auth/biometric/revoke';
  static const statusPath = '/api/v1/auth/biometric/status';

  /// `contract.json#biometricSignIn.apps.offersMax`: the opt-in sheet shows
  /// at most this many times per phone, each after an SMS sign-in.
  static const offersMax = 2;

  /// v0.18.195 revoke fix 2 (`contract.json#biometricSignIn.apps.endedByMovera`):
  /// the refresh answers that delete the kept token; any other answer keeps it.
  static const finalRefusals = {401, 403, 404, 410};

  /// v0.18.195 revoke fix 2 (`apps.endedByMovera`): a session the server
  /// ended with a 401 reason other than `session_expired` (Movera signed the
  /// phone out, a revoke, a reused token): no scan, the token goes and the
  /// SMS sign-in opens. Not refused: the app opened with no session or the
  /// rider signed out herself.
  static bool scanAllowedAfter({required bool refused, String? reason}) =>
      !refused || reason == 'session_expired';

  static const _deviceIdKey = 'movera_bio_device_id';
  static const _phoneKey = 'movera_bio_phone';
  static const _askedOnOpenKey = 'movera_bio_asked_on_open';
  static const _declinedKey = 'movera_bio_declined';
  static const _onKey = 'movera_bio_on';
  static const _offersKey = 'movera_bio_offers';
  static const _subjectKey = 'movera_bio_subject';
  static const _laterAtKey = 'movera_bio_later_at';
  static const _askAgainShownKey = 'movera_bio_ask_again_shown';
  static const _askAgainDaysKey = 'movera_bio_ask_again_days';
  static const _autoScanKey = 'movera_bio_auto_scan';
  static const _countryOnKey = 'movera_bio_country_on';
  static const _keepAfterSignOutKey = 'movera_bio_keep_after_sign_out';

  /// `contract.json#configDefaults.biometricSignIn.askAgainDays` and
  /// `biometricSignIn.askAgainDaysRange` (owner 2026-12-02 answer 3).
  static const askAgainDaysDefault = 30;
  static const askAgainDaysRange = (7, 180);

  final ApiClient _api;
  final BiometricDevice _device;
  final BiometricVault _vault;
  final BiometricPrefs _prefs;
  final Future<String?> Function() _accessToken;
  final TargetPlatform _platform;
  final bool _web;
  final DateTime Function() _now;

  /// The signed-in person's phone, for the masked number on every enrol
  /// (Fable review 2026-12-02, A6: people already signed in too).
  final Future<String?> Function()? _currentPhone;

  /// An SMS sign-in happened since the app started (no choice screen on open).
  bool _smsThisRun = false;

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

  /// Owner 2026-12-02 "Yes, automatic" (`apps.autoScan`): the scan starts by
  /// itself on the sign-in screen; the admin's last value (on when never told).
  Future<bool> autoScan() async => await _prefs.read(_autoScanKey) != '0';

  /// The install id (also sent as X-Movera-Device on the SMS and Apple /
  /// Google sign-in; Fable review 2026-12-02, S1).
  Future<String?> installId() async {
    try {
      return await _deviceId();
    } catch (_) {
      // The store cannot be read now: no header this time (never a new id).
      return null;
    }
  }

  /// Fable round 3 (item 28): the country's Face ID switch as the server last
  /// said (on when never told); the settings row is hidden when it is off.
  Future<bool> countryOn() async => await _prefs.read(_countryOnKey) != '0';

  static const _vaultKey = 'movera_bio_vault';
  static const vaultVersion = 'keystore2';

  /// Fable review 2026-12-02 (A1): once, the token kept the old way is
  /// dropped (no live users yet): Face ID is off on this phone and the next
  /// sign-in is by SMS; the person turns it on again.
  Future<void> migrateVault({
    required Future<void> Function() dropLegacy,
  }) async {
    if (await _prefs.read(_vaultKey) == vaultVersion) return;
    if (await isOn()) await forget();
    await dropLegacy();
    await _prefs.write(_vaultKey, vaultVersion);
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

  /// v0.18.195 (owner 2026-12-02, `apps.quickSignIn`): the masked number
  /// shown under "Välkommen tillbaka"; kept on the phone only.
  Future<void> rememberPhone(String phone) async {
    final masked = maskPhone(phone);
    if (masked != null) await _prefs.write(_phoneKey, masked);
  }

  /// The masked number kept by [rememberPhone], or null.
  Future<String?> maskedPhone() => _prefs.read(_phoneKey);

  /// "+46 70 *** ** 67": the country code, the first 2 digits, the last 2.
  static String? maskPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (!phone.trim().startsWith('+') || digits.length < 8) return null;
    final cc = digits.startsWith('216') || digits.startsWith('212')
        ? 3
        : (digits.startsWith('1') || digits.startsWith('7') ? 1 : 2);
    final rest = digits.substring(cc);
    if (rest.length < 5) return null;
    return '+${digits.substring(0, cc)} ${rest.substring(0, 2)} *** ** '
        '${rest.substring(rest.length - 2)}';
  }

  /// v0.18.195 (owner 2026-12-02 "Yes, build", mockup v2 right side,
  /// `contract.json#biometricSignIn.apps.askSignedIn`): a rider ALREADY signed
  /// in who was never asked gets the Face ID choice screen ONCE on the next
  /// app open; never again after the answer, never right after an SMS sign-in.
  Future<bool> shouldAskOnOpen() async {
    if (!_mobile || _smsThisRun || await isOn()) return false;
    if (!await _askAgainDue()) {
      if (await _prefs.read(_askedOnOpenKey) == '1') return false;
      final offers = int.tryParse(await _prefs.read(_offersKey) ?? '') ?? 0;
      if (offers > 0) return false;
    }
    return await method() != null;
  }

  /// Owner 2026-12-02 answer 3 (`contract.json#biometricSignIn.apps.askAgain`):
  /// after "Ställ in senare" or ‹ Tillbaka the choice screen comes ONCE more,
  /// askAgainDays (the admin's, from the status answer; default 30) later.
  Future<bool> _askAgainDue() async {
    if (await _prefs.read(_declinedKey) == '1') return false;
    if (await _prefs.read(_askAgainShownKey) == '1') return false;
    final at = int.tryParse(await _prefs.read(_laterAtKey) ?? '');
    if (at == null) return false;
    final days =
        int.tryParse(await _prefs.read(_askAgainDaysKey) ?? '') ??
        askAgainDaysDefault;
    final since = _now().difference(
      DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    );
    return since >= Duration(days: days);
  }

  /// "Ställ in senare" or ‹ Tillbaka on the choice screen: the first time,
  /// asked once more after askAgainDays; the second time, never again.
  Future<void> later() async {
    if (await _prefs.read(_laterAtKey) != null) return neverAsk();
    await _prefs.write(_laterAtKey, '${_now().millisecondsSinceEpoch}');
    await _prefs.write(_offersKey, '$offersMax');
    await _prefs.write(_askedOnOpenKey, '1');
  }

  /// v0.18.195 (`apps.choice`): "Använd inte Face ID" / "Ställ in senare i
  /// Inställningar": never offered or asked again on this phone (the
  /// settings switch can still turn it on).
  Future<void> neverAsk() async {
    await _prefs.write(_offersKey, '$offersMax');
    await _prefs.write(_askedOnOpenKey, '1');
    await _prefs.write(_declinedKey, '1');
  }

  /// v0.18.195 (`contract.json#biometricSignIn.status`): tells the server
  /// whether this phone has biometrics and whether the person said no (the
  /// one-time push goes only to capable phones that did not), and reads the
  /// country's switches. Answers askScreen; false when unknown (no answer).
  Future<bool> reportStatus() async {
    if (!_mobile) return false;
    final capable = await method() != null;
    try {
      final answer = await _api.put(
        statusPath,
        body: {
          'deviceId': await _deviceId(),
          'platform': _platform == TargetPlatform.iOS ? 'ios' : 'android',
          'capable': capable,
          'declined': await _prefs.read(_declinedKey) == '1',
        },
      );
      final days = answer['askAgainDays'];
      if (days is int &&
          days >= askAgainDaysRange.$1 &&
          days <= askAgainDaysRange.$2) {
        await _prefs.write(_askAgainDaysKey, '$days');
      }
      // Owner 2026-12-02 "Yes, automatic": kept for when the app is signed out.
      final auto = answer['autoScan'];
      if (auto is bool) await _prefs.write(_autoScanKey, auto ? '1' : '0');
      // v0.18.199 (owner 2026-12-03 "Keep Face ID after logout"): kept for
      // the next "Logga ut".
      final keep = answer['keepAfterSignOut'];
      if (keep is bool) {
        await _prefs.write(_keepAfterSignOutKey, keep ? '1' : '0');
      }
      final enabled = answer['enabled'];
      if (enabled is bool) {
        await _prefs.write(_countryOnKey, enabled ? '1' : '0');
      }
      return answer['askScreen'] == true;
    } catch (_) {
      return false;
    }
  }

  /// The choice screen was shown on open: never asked again on open.
  Future<void> askedOnOpen() async {
    // The second ask after "Ställ in senare" is the last one.
    if (await _prefs.read(_laterAtKey) != null) {
      await _prefs.write(_askAgainShownKey, '1');
    }
    await _prefs.write(_askedOnOpenKey, '1');
    await offered();
  }

  /// After an SMS sign-in: a token kept for ANOTHER account on this phone
  /// (a shared phone) is forgotten, so Face ID never opens someone else's
  /// account. The same account keeps it.
  Future<void> afterSmsSignIn() async {
    _smsThisRun = true;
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
    // S5 decision (Fable round 2): the system scan at enrol time on both
    // platforms, before the server call; sealing then needs no scan.
    {
      try {
        if (!await _confirmAtEnrol(reason)) return false;
      } catch (error) {
        AppLog.warning(
          'auth.biometric',
          extra: {'detail': 'biometrics confirm failed: ${error.runtimeType}'},
        );
        return false;
      }
    }
    final String deviceId;
    try {
      deviceId = await _deviceId();
    } catch (_) {
      // Fable round 3 (S-B2): an unreadable store never makes a new id.
      return false;
    }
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
      await _vault.write(token, reason: reason, newKey: true);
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
    // Fable review 2026-12-02 (A6): the masked number for "Välkommen tillbaka".
    try {
      final phone = await _currentPhone?.call();
      if (phone != null) await rememberPhone(phone);
    } catch (error) {
      AppLog.warning(
        'auth.biometric',
        extra: {'detail': 'masked phone not kept: ${error.runtimeType}'},
      );
    }
    return true;
  }

  /// The app opens with no session (or the session ended by itself): the
  /// phone's scan unlocks the token, then a new session. [save] keeps the
  /// session the way an SMS sign-in does (`AuthRepository`).
  ///
  /// Owner 2026-12-02 (`apps.signingIn`): [onScanned] runs once the scan
  /// unlocked the token, before the server call (the screen shows "Loggar
  /// in…"). When [cancelled] answers true after the server answered (Avbryt),
  /// the next token is still kept (the old one is now spent, Fable review S2)
  /// but no session is opened.
  Future<BiometricUnlock> unlock({
    required String reason,
    required Future<Object> Function(Map<String, dynamic> session) save,
    void Function()? onScanned,
    bool Function()? cancelled,
  }) async {
    if (!await isOn()) return const BiometricUnlock.off();
    final String? token;
    try {
      token = await _vault.read(reason: reason);
    } on BiometricCancelled catch (why) {
      // Fable round 3 (item 24): a lockout or broken hardware is said.
      return BiometricUnlock.cancelled(
        why.kind == 'cancelled' ? null : why.kind,
      );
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
    onScanned?.call();
    Map<String, dynamic> answer;
    try {
      final body = {'deviceId': await _deviceId(), 'biometricToken': token};
      try {
        answer = await _api.post(
          refreshPath,
          body: {...body, ...LimitedSession.signInField},
        );
      } on ApiError catch (error) {
        // A server older than the limited session reads no unknown field
        // (400, before it looks at the token): asked again without it.
        if (error.statusCode != 400) rethrow;
        answer = await _api.post(refreshPath, body: body);
      }
    } on ApiError catch (error) {
      final status = error.statusCode ?? 0;
      if (finalRefusals.contains(status)) {
        // A refusal is final for this token (contract biometricSignIn.refresh).
        await forget();
        return BiometricUnlock.refused(error.reason ?? error.code);
      }
      // v0.18.195 revoke fix 2 (`apps.endedByMovera`): 408, 429 and 5xx are
      // not a refusal; the token stays (Försök igen / Logga in med SMS).
      return const BiometricUnlock.offline();
    } catch (_) {
      return const BiometricUnlock.offline();
    }
    final next = answer['biometricToken'];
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
        // Fable round 3 (item 25): the server forgets this phone too.
        final id = await _prefs.read(_deviceIdKey);
        if (id != null) unawaited(_revokeOnServer(id));
      }
    }
    if (cancelled?.call() ?? false) return const BiometricUnlock.cancelled();
    final result = await save(answer);
    return BiometricUnlock.ok(result);
  }

  /// The switch off: the server forgets this phone, then the token goes.
  Future<void> disable() async {
    final deviceId = await _prefs.read(_deviceIdKey);
    await forget();
    if (deviceId != null) await _revokeOnServer(deviceId);
  }

  /// v0.18.199 (owner 2026-12-03 "Keep Face ID after logout",
  /// `contract.json#biometricSignIn.apps.signedOut`): after "Logga ut" the
  /// token stays while the country keeps Face ID after a sign-out (the last
  /// status answer; on when never told), so the sign-in screen shows the
  /// same Face ID block as on open. Off: the token goes (the v0.18.195 rule).
  Future<void> afterSignOut() async {
    if (await _prefs.read(_keepAfterSignOutKey) == '0') await forget();
  }

  /// This phone only (a refusal; a sign-out with keepAfterSignOut off).
  Future<void> forget() async {
    await _prefs.write(_onKey, null);
    await _prefs.write(_subjectKey, null);
    await _prefs.write(_phoneKey, null);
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

  /// The scan at enrol time: Android's strong-only system prompt when the
  /// vault has it (local_auth may accept weaker face unlock), else local_auth.
  Future<bool> _confirmAtEnrol(String reason) {
    final vault = _vault;
    if (_platform == TargetPlatform.android &&
        vault is BiometricStrongConfirm) {
      return (vault as BiometricStrongConfirm).confirmStrong(reason);
    }
    return _device.confirm(reason);
  }

  Future<String> _deviceId() async {
    final kept = await _prefs.readOrThrow(_deviceIdKey);
    if (kept != null && RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(kept)) {
      return ApiClient.installId = kept;
    }
    final random = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final id =
        'rdr-${List.generate(32, (_) => chars[random.nextInt(chars.length)]).join()}';
    await _prefs.write(_deviceIdKey, id);
    return ApiClient.installId = id;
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

  /// [why]: null (a cancel or a failed scan), 'lockout' or 'unavailable'.
  const BiometricUnlock.cancelled([String? why])
    : state = BiometricUnlockState.cancelled,
      session = null,
      reason = why;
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

  /// The server's 4xx reason on [BiometricUnlockState.refused]; on
  /// [BiometricUnlockState.cancelled] 'lockout' / 'unavailable' or null.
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
  /// [newKey]: at enrol, a new key (Android: a new key pair; the old one
  /// goes only after the new token is sealed). Sealing never asks for a scan
  /// on Android (the public key; Fable round 2 B2).
  Future<void> write(
    String token, {
    required String reason,
    bool newKey = false,
  });

  /// Throws [BiometricCancelled] (cancel, failed scan) or
  /// [BiometricKeyChanged] (a new or removed face / finger: the key is gone).
  Future<String?> read({required String reason});
  Future<void> delete();
}

/// Plain secure storage for the device id, the switch and the offers count.
abstract class BiometricPrefs {
  /// Null when missing or unreadable (a convenience read).
  Future<String?> read(String key);

  /// Null only when missing; throws when the store cannot be read (Fable
  /// round 3, S-B2: the device id is never made again on a read error).
  Future<String?> readOrThrow(String key);

  /// Null deletes it.
  Future<void> write(String key, String? value);
}

class BiometricCancelled implements Exception {
  /// 'cancelled' (a cancel, a failed scan), 'lockout' or 'unavailable'.
  const BiometricCancelled([this.kind = 'cancelled']);
  final String kind;
}

/// Fable round 3 (item 23): a vault that can show the platform's own
/// strong-biometrics-only prompt (Android), used for the scan at enrol.
abstract class BiometricStrongConfirm {
  Future<bool> confirmStrong(String reason);
}

class BiometricKeyChanged implements Exception {
  const BiometricKeyChanged();
}
