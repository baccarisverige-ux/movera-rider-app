import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

/// Payment screens D-1 (P2b foundations, `contract.json#riderPaymentDefaults`):
/// where the rider's per-profile default payment method lives. The ONE
/// interface the app reads and writes it through.
abstract class ProfilePaymentDefaultsRepository {
  /// Both profiles; null from an older server without the route (404).
  Future<ProfilePaymentDefaults?> load();

  /// Sets one profile's default; answers both. [zoneId]: the zone whose
  /// offer the server checks; null = the server's default zone.
  Future<ProfilePaymentDefaults> save(
    RideProfileKind profile,
    PaymentDefault value, {
    String? zoneId,
  });
}

/// `GET / PUT /rider/payment-defaults`.
class ApiProfilePaymentDefaultsRepository
    implements ProfilePaymentDefaultsRepository {
  ApiProfilePaymentDefaultsRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const path = '/api/v1/rider/payment-defaults';

  @override
  Future<ProfilePaymentDefaults?> load() async {
    try {
      return ProfilePaymentDefaults.fromJson(await _api.get(path));
    } on ApiError catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<ProfilePaymentDefaults> save(
    RideProfileKind profile,
    PaymentDefault value, {
    String? zoneId,
  }) async => ProfilePaymentDefaults.fromJson(
    await _api.put(
      zoneId == null || zoneId.isEmpty
          ? path
          : '$path?zoneId=${Uri.encodeQueryComponent(zoneId)}',
      body: {'profile': profile.name, ...value.toJson()},
    ),
  );
}
