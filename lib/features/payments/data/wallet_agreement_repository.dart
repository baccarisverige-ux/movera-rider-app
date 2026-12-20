import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

export 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

abstract interface class WalletAgreementRepository {
  /// [method] is the wire name (`apple_pay` / `google_pay`), [zoneId] the
  /// ride's zone. A missing or malformed answer throws: no wallet ride is
  /// ever sent without a read agreement.
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  });
}

class ApiWalletAgreementRepository implements WalletAgreementRepository {
  ApiWalletAgreementRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const path = '/api/v1/rider/wallet-agreement';

  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  }) async {
    // No zone known: never a GET for a guessed zone.
    if (zoneId.trim().isEmpty) {
      throw const FormatException('wallet_agreement_zone');
    }
    final query = Uri(
      queryParameters: {'method': method, 'zoneId': zoneId},
    ).query;
    final json = await _api.get('$path?$query');
    final version = json['version'];
    final text = json['text'];
    final accepted = json['accepted'];
    if (version is! int ||
        version < 1 ||
        text is! String ||
        text.trim().isEmpty ||
        accepted is! bool) {
      throw const FormatException('wallet_agreement_answer');
    }
    final key = json['publishableKey'];
    return WalletAgreement(
      version: version,
      text: text,
      accepted: accepted,
      publishableKey: key is String && key.trim().isNotEmpty ? key : null,
    );
  }
}
