class OtpChallenge {
  const OtpChallenge({
    required this.phone,
    required this.requestId,
    required this.sessionId,
    required this.expiresAt,
    required this.retryAfter,
    this.link,
    this.codeLength = defaultCodeLength,
  });

  /// The fixed test code of a test number, and every code of a server
  /// before contract v0.18.133 (contract `auth.otp.codeLength`).
  static const defaultCodeLength = 4;

  /// A code sent by SMS (contract v0.18.133 `smsSignIn.codeLength`, owner
  /// 2026-11-19 "6 digits (Rec.)").
  static const smsCodeLength = 6;

  /// `OtpChallenge.codeLength` of the code request's answer: 4 or 6, as
  /// the server says; missing (an older server) or anything else = 4. The
  /// app never guesses the length from the phone number.
  static int codeLengthOf(Object? raw) =>
      raw == smsCodeLength && raw is int ? smsCodeLength : defaultCodeLength;

  final String phone;
  final String requestId;
  final String sessionId;
  final DateTime expiresAt;
  final Duration retryAfter;

  /// How many digits this code has, so how many boxes the code screen
  /// shows: 4 (a test number's code) or 6 (a code sent by SMS).
  final int codeLength;

  /// Whether [code] has exactly this challenge's digits (the last digit
  /// sends it; Verify unlocks).
  bool isCompleteCode(String code) =>
      RegExp('^[0-9]{$codeLength}\$').hasMatch(code);

  /// Set when this code confirms the phone of an Apple or Google sign-in
  /// that is still waiting for a verified number.
  final ProviderLink? link;

  /// Measured with the device clock, which can run ahead of the server's:
  /// a hint only. rider-u73: nothing refuses to send a code because of it;
  /// the server answers `410 otp_expired` for a code that really expired.
  bool get isExpired => !expiresAt.isAfter(DateTime.now().toUtc());

  Duration get remaining {
    final value = expiresAt.difference(DateTime.now().toUtc());
    return value.isNegative ? Duration.zero : value;
  }
}

/// An Apple or Google sign-in the backend accepted but will not finish until
/// the rider verifies a phone number. It carries no session: the app holds
/// only this short-lived link token and saves real tokens once the phone code
/// is verified, so leaving half-way never leaves a phone-less session behind.
class ProviderLink {
  const ProviderLink({
    required this.provider,
    required this.linkToken,
    this.name,
  });

  /// 'apple' or 'google'.
  final String provider;
  final String linkToken;

  /// The rider's name as shared by Apple or Google, when it was.
  final String? name;

  String get providerLabel => provider == 'apple' ? 'Apple' : 'Google';
}

/// Outcome of a verified phone code.
class OtpVerifyResult {
  const OtpVerifyResult({required this.isNewRider, this.limited = false});

  /// The backend has no profile for this rider yet, so the app asks for a
  /// name before the map. Missing from the response means a returning rider.
  final bool isNewRider;

  /// Job 19, F2: a blocked rider, signed in to write to support only.
  final bool limited;
}

/// Outcome of an Apple or Google sign-in.
sealed class ProviderSignInResult {
  const ProviderSignInResult();
}

/// Signed in: the account already has a verified phone.
class ProviderSignedIn extends ProviderSignInResult {
  const ProviderSignedIn({this.limited = false});

  /// See [OtpVerifyResult.limited].
  final bool limited;
}

/// First time with this provider: a phone number must be added and verified.
class ProviderPhoneRequired extends ProviderSignInResult {
  const ProviderPhoneRequired(this.link);

  final ProviderLink link;
}
