import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/limited_session.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/auth/application/pending_rider_name.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/l10n/l10n.dart';

class AuthRepository {
  AuthRepository({ApiClient? api, TokenStore? tokens})
    : _api = api ?? AppScope.instance.api,
      _tokens = tokens ?? AppScope.instance.tokens;

  final ApiClient _api;
  final TokenStore _tokens;

  /// Sends a code to [phone]. With [link], the code also confirms the
  /// phone number of that pending Apple or Google sign-in.
  Future<OtpChallenge> requestOtp({
    required String phone,
    ProviderLink? link,
  }) async {
    final normalized = phone.replaceAll(' ', '').trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(phone, 'phone', 'Phone number is required.');
    }
    final response = await _api.post(
      '/api/v1/auth/otp/request',
      body: {
        'phone': normalized,
        // Contract §8 OtpRequest: which app signs in decides the tokens' actor.
        'app': 'rider',
        if (link != null) 'linkToken': link.linkToken,
        // Contract §8 OtpRequest.locale (v0.18.133 smsSignIn.language): the
        // SMS with the code is written in the app's language.
        if (L10n.codes.contains(L10n.code)) 'locale': L10n.code,
      },
    );
    final requestId = response['requestId'];
    final sessionId = response['sessionId'];
    final expiresAt = DateTime.tryParse('${response['expiresAt'] ?? ''}');
    final retryAfterSeconds = (response['retryAfterSeconds'] as num?)?.toInt();
    if (requestId is! String ||
        requestId.isEmpty ||
        sessionId is! String ||
        sessionId.isEmpty ||
        expiresAt == null ||
        retryAfterSeconds == null ||
        retryAfterSeconds < 0) {
      throw StateError('OTP request response was incomplete.');
    }
    return OtpChallenge(
      phone: normalized,
      requestId: requestId,
      sessionId: sessionId,
      expiresAt: expiresAt.toUtc(),
      retryAfter: Duration(seconds: retryAfterSeconds),
      link: link,
      // Contract v0.18.133 `smsSignIn.codeLengthNote`: the server says how
      // many digits this code has; no field (an older server) = 4.
      codeLength: OtpChallenge.codeLengthOf(response['codeLength']),
    );
  }

  /// Verifies [code] and saves the session only after the backend accepts it.
  Future<OtpVerifyResult> verifyOtp({
    required OtpChallenge challenge,
    required String code,
  }) async {
    final normalizedCode = code.trim();
    // rider-u73: expiry is the server's call (410 otp_expired); the device
    // clock can run minutes ahead and turned every code down.
    if (!challenge.isCompleteCode(normalizedCode)) {
      throw ArgumentError.value(
        code,
        'code',
        'A ${challenge.codeLength}-digit code is required.',
      );
    }
    final response = await _api.post(
      '/api/v1/auth/otp/verify',
      body: {
        'phone': challenge.phone,
        'sessionId': challenge.sessionId,
        'code': normalizedCode,
        if (challenge.link != null) 'linkToken': challenge.link!.linkToken,
        ...LimitedSession.signInField,
      },
    );
    await _persistTokens(response);
    final isNewRider = response['isNewRider'] == true;
    // rider-u74: right after the session exists, so a reload on the name
    // step still asks for the name.
    if (isNewRider) {
      await PendingRiderName.mark(challenge.link?.name);
    } else {
      await PendingRiderName.clear();
    }
    return OtpVerifyResult(
      isNewRider: isNewRider,
      limited: LimitedSession.isLimited(response),
    );
  }

  /// Signs in with Apple or Google: `POST /auth/provider { provider,
  /// idToken, app: rider, name? }` (contract §8, owner G1-B1 "Fix it
  /// (Recommended)"; builds before sent `{ provider }` alone).
  ///
  /// The backend either returns tokens (the account already has a verified
  /// phone) or `PHONE_REQUIRED` with a short-lived link token. In the second
  /// case nothing is saved: the session starts only once the phone code is
  /// verified, so a phone number stays mandatory. A server without the
  /// provider's keys answers `503 unavailable` (`provider_not_configured`).
  Future<ProviderSignInResult> signIn({
    required String provider,
    required String idToken,
    String? name,
  }) async {
    final normalized = provider.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(provider, 'provider', 'Provider is required.');
    }
    if (idToken.trim().isEmpty) {
      throw ArgumentError.value(idToken, 'idToken', 'A token is required.');
    }
    final response = await _api.post(
      '/api/v1/auth/provider',
      body: {
        'provider': normalized,
        'idToken': idToken,
        'app': 'rider',
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        ...LimitedSession.signInField,
      },
    );
    if (response['code'] == 'PHONE_REQUIRED') {
      final linkToken = response['linkToken'];
      if (linkToken is! String || linkToken.isEmpty) {
        throw StateError('Phone-required response had no link token.');
      }
      String? text(Object? value) =>
          value is String && value.trim().isNotEmpty ? value.trim() : null;
      final given = [
        text(response['firstName']),
        text(response['lastName']),
      ].whereType<String>().join(' ');
      return ProviderPhoneRequired(
        ProviderLink(
          provider: normalized,
          linkToken: linkToken,
          name: given.isNotEmpty ? given : text(response['name']) ?? text(name),
        ),
      );
    }
    await _persistTokens(response);
    return ProviderSignedIn(limited: LimitedSession.isLimited(response));
  }

  /// Contract v0.15.0 (owner 2026-10-29, decision 5): a number answered
  /// `403 sign_in_restricted` joins the waiting list; the admin sees it.
  Future<void> joinWaitlist({required String phone, String? locale}) async {
    await _api.post(
      '/api/v1/auth/waitlist',
      body: {
        'phone': phone.replaceAll(' ', '').trim(),
        'app': 'rider',
        if (locale != null) 'locale': locale,
      },
    );
  }

  /// v0.18.189 (contract.json#biometricSignIn.refresh): the session a
  /// biometric unlock opened, saved exactly as an SMS sign-in's.
  Future<OtpVerifyResult> saveBiometricSession(
    Map<String, dynamic> response,
  ) async {
    await _persistTokens(response);
    return OtpVerifyResult(
      isNewRider: false,
      limited: LimitedSession.isLimited(response),
    );
  }

  /// Job 19, F2: the level of the rider who just signed in.
  Future<RiderModeration> readModeration() async =>
      RiderModeration.fromRider(await _api.get('/api/v1/rider/profile'));

  Future<void> _persistTokens(Map<String, dynamic> response) async {
    final access = response['accessToken'];
    final refresh = response['refreshToken'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw StateError('Authentication response did not contain valid tokens.');
    }
    // Counted before the save, so a late sign-out never clears it mid-save.
    signInCount++;
    await _tokens.save(access: access, refresh: refresh);
  }

  /// How many sign-ins this phone saved in this app run. A sign-out that
  /// finds another number than it began with was overtaken by a newer
  /// sign-in and leaves that one alone (the driver app's rule).
  static int signInCount = 0;

  Future<String?> readAccessToken() => _tokens.readAccess();

  Future<bool> hasSession() async {
    final access = await _tokens.readAccess();
    final refresh = await _tokens.readRefresh();
    return access?.isNotEmpty == true && refresh?.isNotEmpty == true;
  }

  /// Forgets the session on this device only (the backend already ended it,
  /// e.g. after an account deletion request).
  Future<void> clearLocalSession() => _tokens.clear();

  /// Ends a session this device must not keep (a sign-in refused because
  /// the previous rider's data could not be wiped). The tokens leave the
  /// device FIRST, so an app killed during the server call does not start
  /// again signed in; the server is then told with the token just removed.
  Future<void> endRefusedSession() async {
    final access = await _tokens.readAccess();
    await _tokens.clear();
    await endSession(access);
  }

  /// Ends the session of [access] on the server, whoever is signed in on
  /// this phone now: the stored session is not touched.
  Future<void> endSession(String? access) async {
    if (access == null || access.isEmpty) return;
    await _api.post('/api/v1/auth/sign-out', accessToken: access);
  }

  Future<void> signOut() async {
    final signIns = signInCount;
    bool own() => signInCount == signIns;
    try {
      await _api.post('/api/v1/auth/sign-out', mayResend: own);
    } finally {
      if (own()) await _tokens.clear();
    }
  }
}
