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
}
