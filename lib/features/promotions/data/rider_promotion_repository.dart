import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';

/// Reads the rider's active promotion from `/api/v1/rider/promotions/active`.
class RiderPromotionRepository {
  RiderPromotionRepository(this._api);

  final ApiClient _api;

  /// The active promotion, or null when the server has none. Throws when
  /// the lookup fails (rider-r5-22: that is not "no promotion").
  Future<RiderPromotion?> fetchActive() async {
    // Audit Phase 4: movera-server does not serve promotions (the path is not
    // in the contract, so every call was a 404). On the contract wire there
    // is no promotion; the discount would come in the quote anyway.
    if (_api.contractWire) return null;
    final body = await _api.get('/api/v1/rider/promotions/active');
    return RiderPromotion.fromJson(body['promotion']);
  }

  /// PROMOTIONS a4 (contract 0.18.213 draft, rider `GET /promotions/mine`):
  /// the promotions this rider is enrolled in, with look, designs and
  /// terms. Setting `promotions.enabled` OFF (the default in every country)
  /// asks nothing and returns none. Not called by any screen yet (b7).
  Future<List<RiderPromotion>> fetchMine({required bool enabled}) async {
    if (!enabled) return const [];
    final body = await _api.get('/api/v1/promotions/mine');
    final list = body['promotions'];
    if (list is! List) return const [];
    return list
        .map(RiderPromotion.fromJson)
        .whereType<RiderPromotion>()
        .toList();
  }
}
