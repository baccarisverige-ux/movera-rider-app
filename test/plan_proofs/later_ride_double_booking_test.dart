import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A stand-in with movera-server's own rules for a booked ride (read on its
/// main, b2b9b248):
/// - src/http/idempotency.ts: the same key and body gives the first answer
///   again; the same key with another body is 409 idempotency_key_reused;
/// - src/trips/service.ts: a price books one ride (409 quote_used);
/// - src/reservations/service.ts: at most 3 open booked rides; a change
///   needs the trip's version (409 version_mismatch with the trip).
class _Server {
  final keys = <String>[];
  final booked = <Map<String, Object?>>[];
  int changes = 0;

  /// The next answers to a booking or a change that get lost on the way
  /// back: the server did the work, the phone hears nothing.
  int loseAnswers = 0;

  int _quotes = 0;
  final _used = <String>{};
  final _answers = <String, (String, Map<String, Object?>)>{};

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (path == '/api/v1/quotes') {
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            {
              'quoteId': 'qte_${++_quotes}',
              'categoryId': category,
              'total': {'amountMinor': 20400, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
              'pickupAt': body['scheduledAt'],
            },
        ],
      });
    }
    final change = path.endsWith('/reschedule');
    if (request.method != 'POST' || (path != '/api/v1/trips' && !change)) {
      return _json({'code': 'not_found', 'message': 'no such route'}, 404);
    }
    final key = request.headers['Idempotency-Key']!;
    keys.add(key);
    final stored = _answers[key];
    if (stored != null) {
      if (stored.$1 != '$path ${request.body}') {
        return _refuse('conflict', 'idempotency_key_reused');
      }
      return _json(stored.$2, change ? 200 : 201);
    }
    final quoteId = body['quoteId'] as String;
    final Map<String, Object?> answer;
    if (change) {
      final trip = booked.single;
      if (body['expectedVersion'] != trip['version']) {
        return _json({
          'code': 'version_mismatch',
          'message': 'The trip changed.',
          'projection': trip,
        }, 409);
      }
      if (!_used.add(quoteId)) return _refuse('conflict', 'quote_used');
      changes++;
      trip['version'] = (trip['version']! as int) + 1;
      answer = {...trip};
    } else {
      if (!_used.add(quoteId)) return _refuse('conflict', 'quote_used');
      if (booked.length >= 3) return _refuse('conflict', 'booked_rides_limit');
      final trip = <String, Object?>{
        'tripId': 'trp_${booked.length + 1}',
        'kind': 'scheduled',
        'status': 'requested',
        'version': 1,
        'categoryId': body['categoryId'],
        'scheduledAt': body['scheduledAt'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'pickup': body['pickup'],
        'dropoff': body['dropoff'],
        'stops': body['stops'],
        'fare': {'amountMinor': 20400, 'currency': 'SEK'},
        'paymentMethod': body['paymentMethod'],
      };
      booked.add(trip);
      answer = {...trip};
    }
    _answers[key] = ('$path ${request.body}', answer);
    if (loseAnswers > 0) {
      loseAnswers--;
      throw http.ClientException('Connection closed before the answer');
    }
    return _json(answer, change ? 200 : 201);
  });

  static http.Response _refuse(String code, String reason) =>
      _json({'code': code, 'reason': reason, 'message': 'No (3).'}, 409);

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
}

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

ReservationController _app(_Server server) => ReservationController(
  store: ApiReservationRepository(
    api: ApiClient(client: server.client, env: _staging),
  ),
);

ReservationDraft _draft({int hour = 8}) => ReservationDraft(
  scheduledPickupAt: DateTime.utc(2026, 11, 5, hour),
  pickup: const ReservationPlace(label: 'A', lat: 59.3326, lng: 18.0649),
  destination: const ReservationPlace(label: 'B', lat: 59.3143, lng: 18.0735),
  categoryId: 'economy',
  categoryName: 'Movera',
  categoryImage: '',
  price: 204,
  paymentMethod: 'Cash',
);

Future<void> _settle(WidgetTester tester, [int steps = 40]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Step 1, proof only: the server books a later ride, its answer is lost and
/// the rider taps again. The tests named FAULT are red until the repair; the
/// ones named TODAY say what happens now and pass.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('FAULT on the real screen: answer lost, Schedule tapped again: '
      'one ride, one key (cash)', (tester) async {
    final server = _Server()..loseAnswers = 1;
    final api = ApiClient(client: server.client, env: _staging);
    final selection = RideSelectionController(
      catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
      quotes: ApiQuoteRepository(api: api),
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Drottninggatan 1, Stockholm',
          pickupAlreadyConfirmed: true,
          destinationAddress: 'Solna Centrum, Solna torg',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3600, 18.0000),
          selection: selection,
          reservations: ReservationController(
            store: ApiReservationRepository(api: api),
          ),
          initialScheduledFor: StockholmSchedule.clampPickup(
            StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
          ),
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.text('Schedule Movera'));
    await _settle(tester);
    expect(server.booked, hasLength(1), reason: 'the server booked it');
    expect(
      find.textContaining("your booking wasn't confirmed"),
      findsOneWidget,
      reason: 'the rider is told it was not confirmed',
    );

    // The message covers the button for a few seconds; then the rider taps.
    await _settle(tester, 80);
    final button = find.text('Schedule Movera').hitTestable();
    expect(button, findsOneWidget, reason: 'the button is there again');
    await tester.tap(button);
    await _settle(tester);
    final booked = server.booked.length;
    final keys = server.keys.toSet().length;
    final payment = server.booked.first['paymentMethod'];
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(payment, 'cash');
    expect((rides: booked, keys: keys), (rides: 1, keys: 1));
  });

  test('FAULT: three lost answers, four taps: still one ride', () async {
    final server = _Server()..loseAnswers = 3;
    final app = _app(server);
    Object? last;
    for (var i = 0; i < 4; i++) {
      try {
        await app.create(_draft());
      } catch (error) {
        last = error;
      }
    }
    expect(
      (rides: server.booked.length, keys: server.keys.toSet().length),
      (rides: 1, keys: 1),
      reason:
          'last answer: ${last is BookLaterRefusedException ? last.reason : last}',
    );
  });

  test(
    'TODAY: a double tap while the first is still sent is one ride',
    () async {
      final server = _Server();
      final app = _app(server);
      await Future.wait([app.create(_draft()), app.create(_draft())]);
      expect(server.booked, hasLength(1));
    },
  );

  test('TODAY: the app is killed after the lost answer; the same ride again '
      'is a second ride', () async {
    final server = _Server()..loseAnswers = 1;
    await expectLater(
      _app(server).create(_draft()),
      throwsA(isA<http.ClientException>()),
    );
    await _app(server).create(_draft());
    expect(server.booked, hasLength(2));
    expect(server.keys.toSet(), hasLength(2));
  });

  test('TODAY: the rider changes the time after the lost answer: the first '
      'ride stays too', () async {
    final server = _Server()..loseAnswers = 1;
    final app = _app(server);
    await expectLater(
      app.create(_draft()),
      throwsA(isA<http.ClientException>()),
    );
    await app.create(_draft(hour: 9));
    expect(server.booked.map((t) => t['scheduledAt']), [
      '2026-11-05T08:00:00.000Z',
      '2026-11-05T09:00:00.000Z',
    ]);
  });

  test('TODAY: edit time, answer lost, saved again: one ride, but the change '
      'is made twice with two keys', () async {
    final server = _Server();
    final app = _app(server);
    final ride = await app.create(_draft());
    server
      ..keys.clear()
      ..loseAnswers = 1;
    final patch = ReservationPatch(
      scheduledPickupAt: DateTime.utc(2026, 11, 5, 9),
      price: 204,
    );
    await expectLater(
      app.update(ride.reservationId, patch),
      throwsA(isA<http.ClientException>()),
    );
    await app.update(ride.reservationId, patch);
    expect(server.booked, hasLength(1));
    expect(server.changes, 2);
    expect(server.keys.toSet(), hasLength(greaterThan(1)));
  });
}
