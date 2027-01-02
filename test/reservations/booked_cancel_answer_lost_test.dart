// A booked ride is cancelled and the answer does not come: the app reads
// the ride again and shows what the server has. Every call goes through the
// app's real repository; the server answers as movera-server does (version
// first, then the state, both refusals with the trip in them; the same key
// gets the first answer again).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/trips/domain/trip.dart'
    show TripCancellationActor;
import 'package:movera_rider/l10n/l10n.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _offline =
    "No connection, so your cancellation wasn't confirmed. Your ride is "
    "still booked — try again when you're back online.";
const _refused = "This ride can't be cancelled right now.";
const _id = 'trp_booked_01';

class _Server {
  /// So many answers to a POST are lost after the server did the work.
  int lose = 0;

  /// The lost answer is a 502 of the gateway, not a dead line.
  bool gateway = false;

  /// Nothing reaches the server.
  bool offline = false;

  /// Reading a ride fails (the line is gone again).
  bool readFails = false;
  String status = 'requested';
  int version = 2;
  int cancels = 0;
  Map<String, Object?>? fee;
  DateTime at = DateTime.now().toUtc().add(const Duration(days: 2));
  final keys = <String?>[];
  final bodies = <Map<String, dynamic>>[];
  final _first = <String, (String, String)>{};

  Map<String, Object?> get trip => {
    'tripId': _id,
    'kind': 'scheduled',
    'status': status,
    'version': version,
    'categoryId': 'economy',
    'scheduledAt': at.toIso8601String(),
    'createdAt': '2026-11-05T05:00:00Z',
    'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'fare': {'amountMinor': 24200, 'currency': 'SEK'},
    'paymentMethod': 'cash',
    if (status.startsWith('cancelled_by_'))
      'cancellation': {'actor': status.split('_').last, 'fee': fee},
  };

  http.Response _json(Object body, [int code = 200]) => http.Response(
    jsonEncode(body),
    code,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> call(http.Request r) async {
    if (offline) throw http.ClientException('no line');
    final path = r.url.path;
    if (r.method == 'GET') {
      if (readFails) throw http.ClientException('no line');
      return path.endsWith('/rider/trips')
          ? _json({
              'items': [trip],
              'nextCursor': null,
            })
          : _json(trip);
    }
    if (path.endsWith('/quotes')) {
      return _json({
        'quotes': [
          {
            'quoteId': 'quo_1',
            'categoryId': 'economy',
            'total': {'amountMinor': 24200, 'currency': 'SEK'},
            'expiresAt': at.toIso8601String(),
          },
        ],
      }, 201);
    }
    final key = r.headers['Idempotency-Key']!;
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    keys.add(key);
    bodies.add(body);
    final http.Response answer;
    if (_first[key] case (final sent, final first)?) {
      answer = sent == r.body
          ? http.Response(first, 200)
          : _json({
              'code': 'conflict',
              'reason': 'idempotency_key_reused',
              'message': '',
            }, 409);
    } else if (body['expectedVersion'] != version) {
      answer = _json({
        'code': 'version_mismatch',
        'message': '',
        'projection': trip,
      }, 409);
    } else if (status != 'requested' && status != 'accepted') {
      answer = _json({
        'code': 'invalid_transition',
        'message': '',
        'projection': trip,
      }, 409);
    } else {
      if (path.endsWith('/cancel')) {
        status = 'cancelled_by_rider';
        cancels++;
      }
      version++;
      _first[key] = (r.body, jsonEncode(trip));
      answer = _json(trip);
    }
    if (lose > 0) {
      lose--;
      if (gateway) return http.Response('<html>', 502);
      throw http.ClientException('connection closed');
    }
    return answer;
  }
}

/// A signed-in rider (an unsigned token: only its `sub` is read).
Future<ApiClient> _api(_Server server) async {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final tokens = MemoryTokenStore();
  await tokens.save(
    access: '${part({'alg': 'none'})}.${part({'sub': 'rider_1'})}.x',
    refresh: 'refresh',
  );
  return ApiClient(env: _env, client: MockClient(server.call), tokens: tokens);
}

void main() {
  late _Server server;
  late ApiReservationRepository repo;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    L10n.use('en');
    server = _Server();
    repo = ApiReservationRepository(api: await _api(server));
    await repo.hydrate();
  });

  /// The cancelled ride, or the words the rider reads.
  Future<(Reservation?, String?)> cancel([String? reason]) async {
    try {
      return (await repo.cancelReservation(_id, reason: reason), null);
    } catch (e) {
      return (null, reservationErrorMessage(e, ReservationAction.cancel));
    }
  }

  ReservationStatus kept() =>
      repo.cached.singleWhere((r) => r.reservationId == _id).status;

  test('control: with an answer the ride is cancelled', () async {
    final (ride, told) = await cancel();
    expect(told, isNull);
    expect(ride!.status, ReservationStatus.cancelled);
    expect(server.keys, hasLength(1));
  });

  for (final gateway in [false, true]) {
    test('${gateway ? 'a server error' : 'no answer'} after the server did it: '
        'cancelled, with the fee the server says, and gone from the booked '
        'rides', () async {
      server
        ..lose = 1
        ..gateway = gateway
        ..fee = {'amountMinor': 5000, 'currency': 'SEK'};
      final (ride, told) = await cancel();
      expect(server.status, 'cancelled_by_rider');
      expect(told, isNull);
      expect(ride!.status, ReservationStatus.cancelled);
      expect(ride.cancellationFee?.amountMinor, 5000);
      expect(kept(), ReservationStatus.cancelled);
      expect(await repo.getUpcomingReservations(), isEmpty);
      expect(server.cancels, 1);
      expect(server.keys, hasLength(1), reason: 'sent once, then read');
    });
  }

  test('the answer lost and the ride cannot be read either: Cancel again is '
      'the same request and is done', () async {
    server
      ..lose = 1
      ..readFails = true;
    final (_, told) = await cancel('wait_too_long');
    expect(told, _offline);
    expect(server.keys, hasLength(1), reason: 'nothing goes out by itself');
    server.readFails = false;
    final (ride, again) = await cancel('other');
    expect(again, isNull);
    expect(ride!.status, ReservationStatus.cancelled);
    expect(server.cancels, 1);
    expect(server.keys.toSet(), hasLength(1), reason: 'the same key');
    expect(server.bodies.map(jsonEncode).toSet(), hasLength(1));
  });

  test('the same after the app was closed: a done cancel', () async {
    server
      ..lose = 1
      ..readFails = true;
    await cancel();
    server.readFails = false;
    // The list on the page is older than the cancel.
    final list = server.version;
    server.version = list - 1;
    server.status = 'requested';
    repo = ApiReservationRepository(api: await _api(server));
    await repo.hydrate();
    server.version = list;
    server.status = 'cancelled_by_rider';
    final (ride, told) = await cancel();
    expect(told, isNull);
    expect(ride!.status, ReservationStatus.cancelled);
    expect(server.cancels, 1);
  });

  test('the cancel never reached the server: still booked, and Cancel again '
      'cancels it once', () async {
    server.offline = true;
    final (_, told) = await cancel();
    expect(told, _offline);
    expect(kept().isUpcoming, isTrue);
    server.offline = false;
    final (ride, again) = await cancel();
    expect(again, isNull);
    expect(ride!.status, ReservationStatus.cancelled);
    expect(server.cancels, 1);
  });

  test('Movera cancelled the ride meanwhile: cancelled, by Movera', () async {
    server
      ..status = 'cancelled_by_admin'
      ..version = 3;
    final (ride, told) = await cancel();
    expect(told, isNull);
    expect(ride!.status, ReservationStatus.cancelled);
    expect(ride.cancellationActor, isNot(TripCancellationActor.rider));
    expect(server.cancels, 0);
  });

  test('control: a ride that is under way is refused as today', () async {
    server
      ..status = 'in_trip'
      ..version = 3;
    final (_, told) = await cancel();
    expect(told, _refused);
  });

  test('control: signed out after a lost answer: the next rider\'s cancel is '
      'a request of its own', () async {
    server.offline = true;
    await cancel();
    repo.clearLocal();
    server.offline = false;
    await repo.hydrate();
    final (_, told) = await cancel();
    expect(told, isNull);
    expect(server.cancels, 1);
  });

  testWidgets('the page: cancelled, and no word about a ride still booked', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ReservationController(store: repo, environment: _env);
    await tester.runAsync(() => c.hydrate(always: true));
    await tester.pumpWidget(
      MaterialApp(
        home: UpcomingReservationPage(reservationId: _id, controller: c),
      ),
    );
    await tester.pump();
    server.lose = 1;
    await tester.tap(find.text('Cancel reservation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel reservation').last);
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('cancel-reason-submit'));
    await tester.ensureVisible(submit);
    await tester.pump();
    await tester.tap(submit);
    final told = <String>{};
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      for (final words in [_offline, _refused]) {
        if (find.text(words).evaluate().isNotEmpty) told.add(words);
      }
    }
    expect(server.status, 'cancelled_by_rider');
    expect(told, isEmpty);
    expect(c.byId(_id)!.status, ReservationStatus.cancelled);
    expect(find.text('Cancel reservation'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  test('control, neighbour: the answer to "change time" lost: changed once, '
      'the new time is shown', () async {
    final now = repo.cached.single;
    final later = now.scheduledPickupAt.add(const Duration(hours: 1));
    server
      ..lose = 1
      ..at = later.toUtc();
    final changed = await repo.updateReservation(
      _id,
      ReservationPatch(scheduledPickupAt: later),
    );
    expect(changed.scheduledPickupAt.isAtSameMomentAs(later), isTrue);
    expect(server.version, 3);
    expect(server.keys.toSet(), hasLength(1));
  });
}
