import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';

/// `GET /rider/pickup-eta?lat&lng` (contract.json#livePickupEta).
class PickupEtaRepository implements PickupEtaSource {
  PickupEtaRepository(this._api);

  final ApiClient _api;

  @override
  Future<PickupEtaAnswer> at(GeoPoint pickup) async {
    final json = await _api.get(
      '/api/v1/rider/pickup-eta'
      '?lat=${pickup.latitude.toStringAsFixed(5)}'
      '&lng=${pickup.longitude.toStringAsFixed(5)}',
    );
    final answer = PickupEtaAnswer.parse(json);
    if (answer == null) {
      throw const ApiError(
        code: 'invalid_answer',
        message: 'The pickup ETA answer could not be read.',
      );
    }
    return answer;
  }
}
