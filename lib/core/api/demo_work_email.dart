/// Payment screens D-5: the demo (in-process mock) server's work e-mail,
/// the same answers as the real server (PR #405) with fixed numbers: no
/// e-mail goes out in the demo; the code is always [demoWorkEmailCode].
abstract final class DemoWorkEmail {
  static const code = '123456';
  static const path = '/api/v1/rider/business-receipt-email';
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static Map<String, dynamic>? _verified;
  static Map<String, dynamic>? _pending;
  static int _next = 0;

  /// Tests start from nothing.
  static void reset() {
    _verified = null;
    _pending = null;
  }
}

/// The demo answer for [path] / [method], or null when it is not this route.
(int, Map<String, dynamic>)? demoWorkEmailAnswer(
  String path,
  String method,
  Map<String, dynamic> body, {
  DateTime? now,
}) {
  if (!path.startsWith(DemoWorkEmail.path)) return null;
  final at = (now ?? DateTime.now()).toUtc();
  if (path == DemoWorkEmail.path && method == 'GET') {
    final pending = DemoWorkEmail._pending;
    final open =
        pending != null &&
        DateTime.parse(pending['expiresAt'] as String).isAfter(at);
    return (
      200,
      {'verified': DemoWorkEmail._verified, 'pending': open ? pending : null},
    );
  }
  if (path == '${DemoWorkEmail.path}/start' && method == 'POST') {
    final email = '${body['email'] ?? ''}'.trim().toLowerCase();
    if (!DemoWorkEmail._email.hasMatch(email)) {
      return (
        400,
        {
          'code': 'invalid_request',
          'message': 'invalid_email',
          'reason': 'invalid_email',
        },
      );
    }
    final pending = {
      'challengeId': 'bre_demo_${++DemoWorkEmail._next}',
      'email': email,
      'expiresAt': at.add(const Duration(minutes: 10)).toIso8601String(),
      'resendAt': at.add(const Duration(seconds: 60)).toIso8601String(),
    };
    DemoWorkEmail._pending = pending;
    return (
      202,
      {
        'challengeId': pending['challengeId'],
        'expiresAt': pending['expiresAt'],
        'resendAt': pending['resendAt'],
        'delivery': 'sent',
      },
    );
  }
  if (path == '${DemoWorkEmail.path}/verify' && method == 'POST') {
    final pending = DemoWorkEmail._pending;
    if (pending == null || pending['challengeId'] != body['challengeId']) {
      return (
        400,
        {
          'code': 'invalid_request',
          'message': 'invalid_email_challenge',
          'reason': 'invalid_email_challenge',
        },
      );
    }
    if (body['code'] != DemoWorkEmail.code) {
      return (
        400,
        {
          'code': 'invalid_request',
          'message': 'invalid_otp_code',
          'reason': 'invalid_otp_code',
        },
      );
    }
    DemoWorkEmail._verified = {
      'email': pending['email'],
      'verifiedAt': at.toIso8601String(),
    };
    DemoWorkEmail._pending = null;
    return (200, Map<String, dynamic>.from(DemoWorkEmail._verified!));
  }
  return null;
}
