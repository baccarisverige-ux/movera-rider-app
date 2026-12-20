/// Payment screens D-5 (owner pictures 9a–9g): the rider's Business work
/// e-mail for ride receipts, as the server holds it
/// (`GET /api/v1/rider/business-receipt-email`).
class WorkEmailState {
  const WorkEmailState({this.verified, this.pending});

  /// The address receipts go to; it stays until a new one is verified.
  final VerifiedWorkEmail? verified;

  /// The code the server sent last and that still works (or null).
  final PendingWorkEmail? pending;
}

class VerifiedWorkEmail {
  const VerifiedWorkEmail({required this.email, required this.verifiedAt});

  final String email;
  final DateTime verifiedAt;
}

class PendingWorkEmail {
  const PendingWorkEmail({
    required this.challengeId,
    required this.email,
    required this.expiresAt,
    required this.resendAt,
  });

  final String challengeId;
  final String email;
  final DateTime expiresAt;

  /// From this moment the server sends a new code for the same address.
  final DateTime resendAt;
}

/// The answer to a start: the code's id and times, and whether the e-mail
/// service took the e-mail (`delivery: sent`).
class WorkEmailStart {
  const WorkEmailStart({
    required this.challengeId,
    required this.expiresAt,
    required this.resendAt,
    required this.sent,
  });

  final String challengeId;
  final DateTime expiresAt;
  final DateTime resendAt;
  final bool sent;
}
