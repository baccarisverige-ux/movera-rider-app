import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/legal/terms_tick.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/auth/application/pending_rider_name.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/data/provider_token_source.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';

class AuthController {
  AuthController({
    AuthRepository? auth,
    PushPermissionGate? pushPermission,
    ProviderTokenSource? providerTokens,
    PushService? push,
  }) : _push = push,
       _auth = auth ?? AuthRepository(),
       _pushPermission = pushPermission,
       _providerTokens = providerTokens ?? defaultProviderTokens;

  /// The real Apple and Google SDKs (one instance: Google initialises once).
  static final ProviderTokenSource defaultProviderTokens =
      PlatformProviderTokenSource();

  /// How many sign-ins this phone saved in this app run.
  static int get signInCount => AuthRepository.signInCount;

  final AuthRepository _auth;
  final PushService? _push;
  final ProviderTokenSource _providerTokens;
  final PushPermissionGate? _pushPermission;
  OtpChallenge? lastChallenge;

  String? get lastPhone => lastChallenge?.phone;

  Future<OtpChallenge> requestOtp({
    required String phone,
    ProviderLink? link,
  }) async {
    final challenge = await _auth.requestOtp(phone: phone, link: link);
    lastChallenge = challenge;
    return challenge;
  }

  Future<OtpVerifyResult> verifyOtp({
    required OtpChallenge challenge,
    required String code,
  }) async {
    final result = await _auth.verifyOtp(challenge: challenge, code: code);
    lastChallenge = null;
    // rider-r5-31: the new rider's name marker (rider-u74) was written by
    // the verify call; a wipe of the previous rider's data must keep it.
    final pendingName = await PendingRiderName.read();
    final owed = await _enterSession(
      phone: challenge.phone,
      pendingName: pendingName,
    );
    if (result.limited) await _showLevel();
    if (owed != null) await PendingRiderName.mark(owed);
    unawaited(_registerPushBestEffort());
    // The server says isNewRider once only: a new rider whose first
    // sign-in was refused (the wipe did not finish) still gets the name
    // step now.
    return owed != null && !result.isNewRider
        ? const OtpVerifyResult(isNewRider: true)
        : result;
  }

  /// Apple or Google: the provider's identity token first, then `POST
  /// /auth/provider`. Null when the rider closed the provider's sheet.
  /// Throws [ProviderUnavailable] when this build cannot ask the provider.
  /// Push registers only once a session exists, which for a first-time
  /// provider rider is after the phone code.
  Future<ProviderSignInResult?> signIn({required String provider}) async {
    final token = await _providerTokens.obtain(provider);
    if (token == null) return null;
    final result = await _auth.signIn(
      provider: provider,
      idToken: token.idToken,
      name: token.name,
    );
    if (result is ProviderSignedIn) {
      // Fable review 2026-12-02 (A4): the shared-phone guard, as after SMS.
      await afterProviderSignIn();
      final owed = await _enterSession(provider: provider);
      if (result.limited) await _showLevel();
      if (owed != null) await PendingRiderName.mark(owed);
      unawaited(_registerPushBestEffort());
    }
    return result;
  }

  /// A different rider than the one whose session expired on this device:
  /// wipe the previous rider's data before the app opens (FLOW-1).
  ///
  /// When that wipe does not finish, the sign-in fails: the new session is
  /// ended (the tokens leave this device first, then the server is told)
  /// and [UserDataWipeIncomplete] is thrown, so the rider is never signed
  /// in next to the previous rider's data. The next sign-in wipes again.
  ///
  /// [pendingName]: the name step this rider owes (a new rider), else null.
  /// Returns the name step to mark once the session is entered: that one,
  /// or the one owed since a refused first sign-in ([UserDataWipe
  /// .noteNameOwed]); null when no name is owed.
  Future<String?> _enterSession({
    String? phone,
    String? provider,
    String? pendingName,
  }) async {
    SignedOutNotice.clear();
    SignedOutNotice.signedIn();
    try {
      final riderId = UserDataWipe.riderIdFor(
        accessToken: await _auth.readAccessToken(),
        phone: phone,
        provider: provider,
      );
      if (riderId == null) return pendingName;
      // Before the wipe: it removes the name marker, and a refusal or a
      // kill in it must not lose the name step.
      if (pendingName != null) await UserDataWipe.noteNameOwed(riderId);
      await UserDataWipe.enterSessionAs(riderId);
      // The terms box ticked on the sign-in page belongs to this account.
      if (await UserDataWipe.recordedRider() case final account?) {
        await TermsTickStore.claim(
          account,
          () => newIdempotencyKey('legal-accept'),
        );
      }
      final owed = await UserDataWipe.takeNameOwed(riderId);
      return pendingName ?? (owed ? '' : null);
    } on UserDataWipeIncomplete {
      try {
        await _auth.endRefusedSession();
      } catch (error) {
        // The tokens are gone either way (cleared before the server call).
        AppLog.warning(
          'auth.enter_session_refused',
          extra: {'error': error.runtimeType.toString()},
        );
      }
      rethrow;
    } catch (error, stackTrace) {
      AppLog.error(
        'auth.enter_session_failed',
        error: error,
        stackTrace: stackTrace,
      );
      return pendingName;
    }
  }

  /// Job 19, F2: a limited sign-in opens on the paused / blocked screen, not
  /// on a map where every call is refused. When the level cannot be read he is
  /// paused without a date, until the next profile read says more.
  Future<void> _showLevel() async {
    try {
      RiderModeration.current.value = await _auth.readModeration();
    } catch (error) {
      AppLog.warning(
        'auth.limited_level_not_read',
        extra: {'error': error.runtimeType.toString()},
      );
      RiderModeration.current.value = const RiderModeration(
        level: ModerationLevel.paused,
      );
    }
  }

  Future<bool> hasSession() => _auth.hasSession();

  /// v0.18.189 (contract.json#biometricSignIn): the phone's scan instead of
  /// an SMS code. On success the session is entered as an SMS sign-in's
  /// (the previous rider's data check, push); else nothing changes.
  Future<BiometricUnlock> unlockWithBiometrics(
    BiometricSignIn biometrics, {
    required String reason,
    void Function()? onScanned,
    bool Function()? cancelled,
  }) async {
    final result = await biometrics.unlock(
      reason: reason,
      save: _auth.saveBiometricSession,
      onScanned: onScanned,
      cancelled: cancelled,
    );
    if (result.state == BiometricUnlockState.ok) {
      lastChallenge = null;
      // Face ID has no terms box: an unfinished try's tick is not its own.
      await TermsTickStore.ticked(null);
      final owed = await _enterSession();
      if (result.session case OtpVerifyResult(limited: true)) {
        await _showLevel();
      }
      if (owed != null) await PendingRiderName.mark(owed);
      unawaited(_registerPushBestEffort());
    }
    return result;
  }

  /// Fable review 2026-12-02 (A4): after an Apple / Google sign-in, a Face ID
  /// token kept for ANOTHER account on this phone is forgotten (a shared
  /// phone), exactly as after an SMS sign-in.
  Future<void> afterProviderSignIn() async {
    await BiometricSignIn.instance?.afterSmsSignIn();
  }

  /// Contract v0.15.0 (decision 5): `POST /auth/waitlist`.
  Future<void> joinWaitlist({required String phone, String? locale}) =>
      _auth.joinWaitlist(phone: phone, locale: locale);

  /// Contract v0.15.0 (decision 6): the test numbers, test builds only.

  /// Registers push only for a rider who already accepted the in-app
  /// explanation (UI-17); a first sign-in sees the explanation on Home
  /// instead of a cold OS prompt. rider-u67: sign-in does not wait for it
  /// (Firebase, getToken and the device POST can take 15 s or more on a
  /// poor connection); it runs on while the app opens.
  Future<void> _registerPushBestEffort() async {
    try {
      await (_pushPermission ?? AppScope.instance.pushPermission)
          .registerIfConsented(logEvent: 'auth.push_registration_deferred');
    } catch (error) {
      AppLog.warning(
        'auth.push_registration_deferred',
        extra: {'error': error.runtimeType.toString()},
      );
    }
  }

  /// Ends the session and removes everything the rider left on this device
  /// (UserDataWipe), even when the backend cannot be reached. Overtaken by
  /// a newer sign-in it stops: what is on the phone is that one's (another
  /// rider's sign-in already wiped the last rider's data). Its own session
  /// still ends on the server.
  Future<void> signOut() async {
    final signIns = signInCount;
    bool overtaken() => signInCount != signIns;
    // v0.18.5 auth.signedOut.ownSignOut: no message after the rider's own
    // Sign out. Fable round 1 (v0.18.199): marked before the server is
    // called, so a background 401 is never read as "ended by Movera".
    SignedOutNotice.beginOwnSignOut();
    // v0.18.5 legal: nothing to accept while signed out.
    _legalSignedOut();
    final own = await _ownToken(overtaken);
    if (overtaken()) return _endOvertaken(own);
    // Queued cancels still go out with this rider's own session.
    await UserDataWipe.flushPendingCancels();
    if (overtaken()) return _endOvertaken(own);
    // Contract v0.18.148: a kept SOS stops here (the wipe removes it) and
    // is told as not sent.
    await SosSender.signedOut();
    if (overtaken()) return _endOvertaken(own);
    // Unregister while the access token is still available. Even when the
    // backend is unreachable, FirebasePushService deletes the local token so a
    // signed-out Rider cannot keep receiving notifications for that session.
    try {
      await (_push ?? AppScope.instance.push).unregister();
    } catch (error) {
      AppLog.warning(
        'auth.push_unregister_deferred',
        extra: {'error': error.toString()},
      );
    }
    if (overtaken()) return _endOvertaken(own);
    try {
      await _auth.signOut();
    } finally {
      // Local wipe even when the backend sign-out fails (tokens are cleared
      // the same way in AuthRepository.signOut).
      if (!overtaken()) await UserDataWipe.run();
      // v0.18.199 (contract.json#biometricSignIn.apps.signedOut): the token
      // stays while the country keeps Face ID after a sign-out (default on);
      // off, the server ended this phone's Face ID and the token goes too.
      if (!overtaken()) await BiometricSignIn.instance?.afterSignOut();
    }
  }

  /// The access token of the session a sign-out ends, read at its start.
  /// Null when it cannot be read, or when a sign-in came meanwhile (then it
  /// may be that one's).
  Future<String?> _ownToken(bool Function() overtaken) async {
    try {
      final token = await _auth.readAccessToken();
      return overtaken() ? null : token;
    } catch (_) {
      return null;
    }
  }

  /// A newer sign-in came before the server was told: the old session is
  /// ended with its own token, the new one is not touched.
  Future<void> _endOvertaken(String? own) async {
    try {
      await _auth.endSession(own);
    } catch (error) {
      AppLog.warning(
        'auth.overtaken_sign_out_not_confirmed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
  }

  static void _legalSignedOut() {
    try {
      AppScope.instance.legal.signedOut();
    } catch (_) {
      // No app scope (tests of the controller alone).
    }
  }

  /// Ends the session on this device without calling the backend, which has
  /// already ended it (an accepted account deletion revokes the rider's
  /// sessions and push devices). Same local wipe as [signOut].
  Future<void> signOutLocally() async {
    _legalSignedOut();
    await SosSender.signedOut();
    try {
      await _auth.clearLocalSession();
    } finally {
      await UserDataWipe.run();
      await BiometricSignIn.instance?.forget();
    }
  }
}
