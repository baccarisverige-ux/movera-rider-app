import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan your ride step 5e: the road-km store only feeds the Plan your ride
/// rows. Choose your ride's prices, trip time and distance are the same
/// with a full store as with an empty one, and it sends the same request.
const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _from = GeoPoint(59.3326, 18.0649);
const _to = GeoPoint(59.3430, 18.0496);

Future<(RideQuote, String)> _ask() async {
  late String sent;
  final api = ApiClient(
    env: _staging,
    client: MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>
        ..remove('idempotencyKey');
      sent = jsonEncode(body);
      return http.Response(
        jsonEncode({
          'quotes': [
            {
              'quoteId': 'qte_same',
              'categoryId': 'economy',
              'total': {'amountMinor': 21700, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': '2099-01-01T00:00:00Z',
              'pickup': {'lat': _from.latitude, 'lng': _from.longitude},
              'dropoff': {'lat': _to.latitude, 'lng': _to.longitude},
              'stops': <Object>[],
              'tripSeconds': 840,
              'tripMeters': 2100,
            },
          ],
        }),
        201,
      );
    }),
  );
  final q = await ApiQuoteRepository(api: api).quote(
    rideType: 'economy',
    distanceMeters: 1500,
    pickup: 'Sergels torg 1',
    destination: 'Odenplan 1',
    pickupPoint: _from,
    destinationPoint: _to,
  );
  return (q, sent);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a filled store changes nothing in Choose your ride', () async {
    SharedPreferences.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
    final (empty, sentEmpty) = await _ask();
    for (var i = 0; i < 50; i++) {
      await PlaceRoadRatioStore.shared.record(
        address: i == 0 ? 'Odenplan 1' : 'P$i',
        from: _from,
        to: _to,
        roadMeters: 9999,
      );
    }
    final (full, sentFull) = await _ask();
    expect(sentFull, sentEmpty);
    expect(full.totalMinor, empty.totalMinor);
    expect(full.tripSeconds, empty.tripSeconds);
    expect(full.tripMinutes, empty.tripMinutes);
    expect(full.tripMeters, 2100);
    expect(full.tripMeters, empty.tripMeters);
  });
}
