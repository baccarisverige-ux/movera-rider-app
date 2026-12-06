// Plan your ride step 5c (Fable 2026-12-06): what Choose your ride priced,
// kept per drop-off address (prefs movera_place_road_ratio_v1, at most 50,
// oldest out), written only for a trip with NO stops and tripMeters > 0.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _from = GeoPoint(59.3326, 18.0649);
const _to = GeoPoint(59.3430, 18.0496);

Future<void> _quote({
  Object? tripMeters = 2100,
  List<RouteStop> stops = const [],
  String destination = 'Odenplan 1, 113 22 Stockholm',
}) async {
  final api = ApiClient(
    env: _staging,
    client: MockClient(
      (request) async => http.Response(
        jsonEncode({
          'quotes': [
            {
              'quoteId': 'qte_${request.hashCode}',
              'categoryId': 'economy',
              'total': {'amountMinor': 21700, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': '2099-01-01T00:00:00Z',
              'pickup': {'lat': _from.latitude, 'lng': _from.longitude},
              'dropoff': {'lat': _to.latitude, 'lng': _to.longitude},
              'stops': <Object>[],
              'tripMeters': ?tripMeters,
            },
          ],
        }),
        201,
      ),
    ),
  );
  await ApiQuoteRepository(api: api).quote(
    rideType: 'economy',
    distanceMeters: 1500,
    pickup: 'Sergels torg 1',
    destination: destination,
    pickupPoint: _from,
    destinationPoint: _to,
    stops: stops,
  );
  // The write is not awaited by the quote; let it land.
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlaceRoadRatioStore store;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
    store = PlaceRoadRatioStore.shared;
  });

  test('the key and the limit', () {
    expect(PlaceRoadRatioStore.prefsKey, 'movera_place_road_ratio_v1');
    expect(PlaceRoadRatioStore.maxEntries, 50);
  });

  test('record: road, straight and start kept, address case-free', () async {
    await store.record(
      address: 'Odenplan 1, 113 22 Stockholm',
      from: _from,
      to: _to,
      roadMeters: 2100,
    );
    final e = store.entryFor('ODENPLAN 1, 113 22 stockholm ')!;
    expect(e.roadMeters, 2100);
    expect(e.straightMeters, inInclusiveRange(1350, 1450));
    expect(e.from.latitude, _from.latitude);
    // Persisted under the key; a fresh load reads it back.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PlaceRoadRatioStore.prefsKey), isNotNull);
    store.clearMemory();
    expect(store.entryFor('Odenplan 1, 113 22 Stockholm'), isNull);
    await store.load();
    expect(store.entryFor('Odenplan 1, 113 22 Stockholm')!.roadMeters, 2100);
  });

  test('a later quote overwrites', () async {
    for (final road in [2100, 2500]) {
      await store.record(address: 'A', from: _from, to: _to, roadMeters: road);
    }
    expect(store.entryFor('a')!.roadMeters, 2500);
  });

  test('at most 50, the oldest goes out', () async {
    for (var i = 0; i < 51; i++) {
      await store.record(address: 'P$i', from: _from, to: _to, roadMeters: 999);
    }
    expect(store.entryFor('P0'), isNull);
    expect(store.entryFor('P1'), isNotNull);
    expect(store.entryFor('P50'), isNotNull);
    store.clearMemory();
    await store.load();
    expect(store.entryFor('P0'), isNull);
    expect(store.entryFor('P50'), isNotNull);
  });

  test('Choose your ride quotes with tripMeters, no stops: written', () async {
    await _quote();
    expect(store.entryFor('Odenplan 1, 113 22 Stockholm')?.roadMeters, 2100);
  });

  test('a trip with a stop: not written', () async {
    await _quote(
      stops: const [
        RouteStop(address: 'Hötorget 1', latitude: 59.335, longitude: 18.063),
      ],
    );
    expect(store.entryFor('Odenplan 1, 113 22 Stockholm'), isNull);
  });

  test('tripMeters 0 or absent: not written', () async {
    await _quote(tripMeters: 0);
    await _quote(tripMeters: null, destination: 'Other 2');
    expect(store.entryFor('Odenplan 1, 113 22 Stockholm'), isNull);
    expect(store.entryFor('Other 2'), isNull);
  });
}
