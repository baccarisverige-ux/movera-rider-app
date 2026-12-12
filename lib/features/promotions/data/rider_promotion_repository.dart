import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';

/// Reads the rider's active promotion from `/api/v1/rider/promotions/active`.
class RiderPromotionRepository {
  RiderPromotionRepository(this._api);

  final ApiClient _api;

  /// The active promotion, or null when the server has none. Throws when
  /// the lookup fails (rider-r5-22: that is not "no promotion").
  Future<RiderPromotion?> fetchActive() async {
    // Audit Phase 4: movera-server did not serve promotions (every call was
    // a 404), so the contract wire never asked ([askOnContractWire] false
    // brings that back). Owner 2026-12-11 (Home promotion tab): the server
    // serves `{ "promotion": ActivePromotion | null }`; a 404 (a server
    // without it yet) is no promotion. The price always comes from the
    // quote; nothing is computed from this answer.
    if (_api.contractWire && !askOnContractWire) return null;
    try {
      final body = await _api.get('/api/v1/rider/promotions/active');
      return RiderPromotion.fromJson(body['promotion']);
    } on ApiError catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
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

  /// Whether the live (contract) wire asks for the active promotion.
  static bool askOnContractWire = true;
}
