import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ledger J23c (worker 5, 2026-12-22): a terminal picked on a route change
/// goes to the server as at a booking (`Place.airportPointId`), and a point
/// the server does not take any more is said and forgotten. Stand-in server
/// with the rules of #428 (src/trips/routeChange.ts withAirportNames).
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
const _t5 = AirportPoint(
  pointId: 'arn_t5',
  label: 'Terminal 5',
  at: GeoPoint(59.6519, 17.9186),
);
const _label = 'ARN · Terminal 5, Stockholm Arlanda';
const _elsewhere = GeoPoint(59.3426, 18.0498);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

class _Server {
  /// False: the admin took the terminal away (or closed the airport).
  bool terminalOpen = true;
  final asked = <Map<String, dynamic>>[];
  int terminalReads = 0;

  late final ApiClient api = ApiClient(
    env: _live,
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.startsWith('/api/v1/rider/airports/')) {
        terminalReads++;
        return _json({
          'airportId': 'arn',
          'code': 'ARN',
          'name': 'Stockholm Arlanda',
          'center': {'lat': 59.65, 'lng': 17.92},
          'radiusMeters': 4000,
          'points': [
            {
              'pointId': 'arn_t4',
              'label': 'Terminal 4',
              'lat': 59.6479,
              'lng': 17.93,
            },
          ],
        });
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      asked.add(body);
      final places = [
        ?body['pickup'] as Map?,
        ?body['dropoff'] as Map?,
        ...(body['stops'] as List? ?? const []).cast<Map>(),
      ];
      if (!terminalOpen && places.any((p) => p['airportPointId'] != null)) {
        return _json({
          'code': 'invalid_request',
          'message':
              'This airport pickup point is not available. Choose a terminal '
              'again.',
          'reason': 'airport_point_invalid',
        }, 400);
      }
      if (path == '/api/v1/quotes') {
        return _json({
          'quotes': [
            {
              'quoteId': 'qte_airport_${asked.length}',
              'categoryId': 'economy',
              'total': {'amountMinor': 60000, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': '2099-01-01T00:00:00Z',
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
            },
          ],
        });
      }
      return _json({
        'routeQuoteId': 'rq_1',
        'tripId': 'trp_1',
        'total': {'amountMinor': 60000, 'currency': 'SEK'},
        'difference': {'amountMinor': 34100, 'currency': 'SEK'},
        'expiresAt': '2099-01-01T00:00:00Z',
      }, 201);
    }),
  );
}

class _Geo implements GeocodingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

RideSnapshot _ride() => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1',
  destinationAddress: 'Odenplan 2',
  pickupLat: 59.3293,
  pickupLng: 18.0686,
  destinationLat: _elsewhere.latitude,
  destinationLng: _elsewhere.longitude,
  rideType: 'Movera',
  categoryId: 'economy',
  price: 259,
  paymentMethod: 'cash',
  paymentMethodId: 'cash',
  rideId: 'trp_1',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => L10n.use('en'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AirportPlaceMemory.clear();
    // The terminal screen remembers the point she picked.
    AirportPlaceMemory.remember(_t5);
  });

  RouteChangeController changes(_Server server) => RouteChangeController(
    api: server.api,
    geocoding: _Geo(),
    session: RideSession()
      ..rideId = 'trp_1'
      ..observeProjectionVersion('trp_1', 4),
    zoneAllows: true,
    maxStops: 3,
  );

  Future<Object> price(
    RouteChangeController controller, {
    GeoPoint to = _elsewhere,
    String name = 'Odenplan 2',
    GeoPoint? from,
    List<GeoPoint> stops = const [],
  }) async {
    try {
      return await controller.preview(
        ride: _ride(),
        pickupAddress: from == null ? null : _label,
        pickupPoint: from,
        destinationAddress: name,
        destinationPoint: to,
        stops: [for (final _ in stops) 'Fridhemsplan'],
        stopPoints: stops,
      );
    } on RouteChangeException catch (error) {
      return error.message;
    }
  }

  test('a new destination at a picked terminal names it', () async {
    final server = _Server();
    final quote = await price(changes(server), to: _t5.at, name: _label);
    expect(quote, isA<RouteChangeQuote>());
    expect(server.asked.single['dropoff'], {
      'address': _label,
      'lat': _t5.at.latitude,
      'lng': _t5.at.longitude,
      'airportPointId': 'arn_t5',
    });
  });

  test(
    'a pickup moved to a picked terminal while searching names it',
    () async {
      final server = _Server();
      await price(changes(server), from: _t5.at);
      expect(
        (server.asked.single['pickup'] as Map)['airportPointId'],
        'arn_t5',
      );
    },
  );

  test('control: any other place goes out as before', () async {
    final server = _Server();
    await price(changes(server), stops: const [GeoPoint(59.3326, 18.0296)]);
    expect(server.asked.single, {
      'expectedVersion': 4,
      'dropoff': {
        'address': 'Odenplan 2',
        'lat': _elsewhere.latitude,
        'lng': _elsewhere.longitude,
      },
      'stops': [
        {'address': 'Fridhemsplan', 'lat': 59.3326, 'lng': 18.0296},
      ],
    });
  });

  test('the terminal is gone: "Choose your terminal", asked once, and the '
      'next try goes without it', () async {
    final server = _Server()..terminalOpen = false;
    final controller = changes(server);
    expect(
      await price(controller, to: _t5.at, name: _label),
      L10n.current.airportChooseTerminal,
    );
    expect(server.asked, hasLength(1));
    expect(
      await price(controller, to: _t5.at, name: _label),
      isA<RouteChangeQuote>(),
    );
    expect(
      (server.asked.last['dropoff'] as Map).containsKey('airportPointId'),
      isFalse,
    );
  });

  test('a stop at the terminal is forgotten too, on a route change and on '
      'the first price', () async {
    bool named(Map<String, dynamic> body) => (body['stops'] as List).any(
      (s) => (s as Map)['airportPointId'] != null,
    );
    final server = _Server()..terminalOpen = false;
    final controller = changes(server);
    await price(controller, stops: [_t5.at]);
    expect(named(server.asked.single), isTrue, reason: 'set-up');
    expect(await price(controller, stops: [_t5.at]), isA<RouteChangeQuote>());
    expect(named(server.asked.last), isFalse);

    AirportPlaceMemory.remember(_t5);
    server.asked.clear();
    final quotes = ApiQuoteRepository(api: server.api);
    Future<void> ask() => quotes.quote(
      rideType: 'economy',
      distanceMeters: 40000,
      pickup: 'Sergels torg 1',
      destination: 'Odenplan 2',
      pickupPoint: const GeoPoint(59.3293, 18.0686),
      destinationPoint: _elsewhere,
      stops: [
        RouteStop(
          address: _label,
          latitude: _t5.at.latitude,
          longitude: _t5.at.longitude,
        ),
      ],
    );
    await expectLater(ask(), throwsA(isA<ApiError>()));
    expect(named(server.asked.single), isTrue, reason: 'set-up');
    await ask();
    expect(named(server.asked.last), isFalse);
  });

  test('after the refusal the terminals are read again, not taken from what '
      'was kept', () async {
    final server = _Server()..terminalOpen = false;
    final airports = AirportRepository(get: server.api.get);
    await airports.airport('arn');
    await airports.airport('arn');
    expect(server.terminalReads, 1, reason: 'set-up: kept for 5 minutes');
    await price(changes(server), to: _t5.at, name: _label);
    final fresh = await airports.airport('arn');
    expect(server.terminalReads, 2);
    expect(fresh!.points.map((p) => p.pointId), ['arn_t4']);
  });

  test('the first price question: refused once, the next one goes without '
      'the terminal', () async {
    final server = _Server()..terminalOpen = false;
    final quotes = ApiQuoteRepository(api: server.api);
    Future<Object> ask() async {
      try {
        return await quotes.quote(
          rideType: 'economy',
          distanceMeters: 40000,
          pickup: 'Sergels torg 1',
          destination: _label,
          pickupPoint: const GeoPoint(59.3293, 18.0686),
          destinationPoint: _t5.at,
        );
      } catch (error) {
        return 'refused';
      }
    }

    expect(await ask(), 'refused');
    expect((server.asked.single['dropoff'] as Map)['airportPointId'], 'arn_t5');
    expect(await ask(), isNot('refused'));
    expect(
      (server.asked.last['dropoff'] as Map).containsKey('airportPointId'),
      isFalse,
    );
  });
}
