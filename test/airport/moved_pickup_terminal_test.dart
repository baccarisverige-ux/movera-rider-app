import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/pickup_move_controller.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// L-MOVED-PICKUP-TERMINAL, rider part (ledger row 911; server fa03d709):
/// when the rider moves her pickup to another terminal, the move names
/// that terminal (Place.airportPointId; the server writes its label), and
/// the server's 400 airport_point_invalid is said in plain words
/// ("Choose your terminal", as on a route change), in en / sv / fr.
void main() {
  const live = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://x.invalid',
  );
  // Two terminals of one airport, about 150 m apart (no real data).
  const terminal4 = AirportPoint(
    pointId: 't4',
    label: 'Terminal 4',
    at: GeoPoint(59.6497, 17.9290),
  );

  tearDown(() {
    L10n.use('en');
    AirportPlaceMemory.clear();
  });

  test('a move to another terminal the rider picked names it', () async {
    final bodies = <Map<String, dynamic>>[];
    final api = ApiClient(
      env: live,
      client: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'projection': {
              'tripId': 'trp_1',
              'version': 5,
              'pickup': {
                'address': 'ARN · Terminal 4',
                'lat': terminal4.at.latitude,
                'lng': terminal4.at.longitude,
                'airportPointId': 't4',
                'airportLabel': 'ARN · Terminal 4',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    AirportPlaceMemory.remember(terminal4);
    await PickupMoveController(
      api: api,
    ).move(tripId: 'trp_1', address: 'Terminal 4', to: terminal4.at);
    expect(bodies.single['pickup'], containsPair('airportPointId', 't4'));
  });

  for (final (language, words) in const [
    ('en', 'Choose your terminal'),
    ('sv', 'Välj din terminal'),
    ('fr', 'Choisissez votre terminal'),
  ]) {
    test(
      '400 airport_point_invalid is said in plain words ($language)',
      () async {
        L10n.use(language);
        final api = ApiClient(
          env: live,
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'code': 'invalid_request',
                'reason': 'airport_point_invalid',
                'message': 'not a point',
              }),
              400,
              headers: {'content-type': 'application/json'},
            ),
          ),
        );
        AirportPlaceMemory.remember(terminal4);
        await expectLater(
          PickupMoveController(
            api: api,
          ).move(tripId: 'trp_1', address: 'Terminal 4', to: terminal4.at),
          throwsA(
            isA<PickupMoveException>().having(
              (e) => e.message,
              'message',
              words,
            ),
          ),
        );
        // The refused terminal is forgotten: the next try goes without it.
        expect(
          AirportPlaceMemory.pointIdAt(
            terminal4.at.latitude,
            terminal4.at.longitude,
          ),
          isNull,
        );
      },
    );
  }

  group('the airport around the new spot (AirportRepository.at)', () {
    const terminal5 = AirportPoint(
      pointId: 't5',
      label: 'Terminal 5',
      at: GeoPoint(59.6510, 17.9290),
    );
    const airport = AirportPickup(
      airportId: 'ARN',
      code: 'ARN',
      name: 'Example airport',
      city: 'Example',
      center: GeoPoint(59.6500, 17.9290),
      radiusMeters: 2000,
      points: [terminal4, terminal5],
    );

    Future<Map<String, dynamic>> sent(
      GeoPoint to,
      Future<AirportPickup?> Function(double, double) at,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      final api = ApiClient(
        env: live,
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'projection': {'tripId': 'trp_1', 'version': 5},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await PickupMoveController(
        api: api,
        airportAt: at,
      ).move(tripId: 'trp_1', address: 'x', to: to);
      return bodies.single['pickup'] as Map<String, dynamic>;
    }

    test('about 10 m from Terminal 5: names Terminal 5', () async {
      final pickup = await sent(
        const GeoPoint(59.65109, 17.9290),
        (_, _) async => airport,
      );
      expect(pickup['airportPointId'], 't5');
    });

    test('about 60 m from any terminal: names none', () async {
      final pickup = await sent(
        const GeoPoint(59.65155, 17.9290),
        (_, _) async => airport,
      );
      expect(pickup.containsKey('airportPointId'), isFalse);
    });

    test('the airport cannot be read: the move goes as before', () async {
      final pickup = await sent(
        const GeoPoint(59.65109, 17.9290),
        (_, _) async => throw Exception('offline'),
      );
      expect(pickup.containsKey('airportPointId'), isFalse);
      expect(pickup['lat'], 59.65109);
    });
  });
}
