import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';

/// Payment screens D-5: the rider's work e-mail on the server (PR #405).
/// `GET /api/v1/rider/business-receipt-email`, `POST …/start {email}`,
/// `POST …/verify {challengeId, code}`. The address goes in the body only
/// (never in a path, so never in a log line).
abstract interface class BusinessReceiptEmailRepository {
  /// The state; null when this server has no such route (an older server:
  /// the section is not shown).
  Future<WorkEmailState?> load();

  Future<WorkEmailStart> start(String email);

  Future<VerifiedWorkEmail> verify(String challengeId, String code);
}

class ApiBusinessReceiptEmailRepository
    implements BusinessReceiptEmailRepository {
  ApiBusinessReceiptEmailRepository(this._api);

  static const path = '/api/v1/rider/business-receipt-email';

  final ApiClient _api;

  @override
  Future<WorkEmailState?> load() async {
    final Map<String, dynamic> json;
    try {
      json = await _api.get(path);
    } on ApiError catch (error) {
      // An older server answers 404 for a route it does not have.
      if (error.statusCode == 404) return null;
      rethrow;
    }
    return workEmailStateFromJson(json);
  }

  @override
  Future<WorkEmailStart> start(String email) async {
    final json = await _api.post('$path/start', body: {'email': email});
    return WorkEmailStart(
      challengeId: json['challengeId'] as String,
      expiresAt: DateTime.parse(json['expiresAt'] as String),
      resendAt: DateTime.parse(json['resendAt'] as String),
      // Only `sent` means an e-mail went out; anything else (pending_provider,
      // nothing from a server that does not say) is not sent.
      sent: json['delivery'] == 'sent',
    );
  }

  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) async {
    final json = await _api.post(
      '$path/verify',
      body: {'challengeId': challengeId, 'code': code},
    );
    return VerifiedWorkEmail(
      email: json['email'] as String,
      verifiedAt: DateTime.parse(json['verifiedAt'] as String),
    );
  }
}

/// The GET answer; anything that is not the expected shape reads as nothing.
WorkEmailState workEmailStateFromJson(Map<String, dynamic> json) {
  final v = json['verified'];
  final p = json['pending'];
  return WorkEmailState(
    verified:
        v is Map<String, dynamic> &&
            v['email'] is String &&
            v['verifiedAt'] is String
        ? VerifiedWorkEmail(
            email: v['email'] as String,
            verifiedAt: DateTime.parse(v['verifiedAt'] as String),
          )
        : null,
    pending:
        p is Map<String, dynamic> &&
            p['challengeId'] is String &&
            p['email'] is String &&
            p['expiresAt'] is String &&
            p['resendAt'] is String
        ? PendingWorkEmail(
            challengeId: p['challengeId'] as String,
            email: p['email'] as String,
            expiresAt: DateTime.parse(p['expiresAt'] as String),
            resendAt: DateTime.parse(p['resendAt'] as String),
          )
        : null,
  );
}
