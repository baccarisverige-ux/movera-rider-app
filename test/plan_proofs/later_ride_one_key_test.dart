import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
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

  /// Every booking or change as it left the phone: key and exact body.
  final sent = <(String, String)>[];
  final booked = <Map<String, Object?>>[];
  int changes = 0;

  /// The next answers to a booking or a change that get lost on the way
  /// back: the server did the work, the phone hears nothing.
  int loseAnswers = 0;

  /// The next bookings or changes that never reach the server.
  int loseRequests = 0;

  /// The next bookings or changes answered 503 server_busy (the first one is
  /// still running, src/db/db.ts isDatabaseBusy).
  int busy = 0;

  /// The next reads of one ride that find no network.
  int loseReads = 0;

  /// The refusal of the next read of one ride: its status.
  int? refuseRead;

  /// Runs once, right after a request found no network.
  Future<void> Function()? afterLost;

  /// The refusal of the next booking that is new to the server.
  String? refuse;

  /// The server's price now.
  int price = 20400;

  final _priced = <String, int>{};
  final _expired = <String>{};

  /// Every price given so far runs out.
  void expirePrices() => _expired.addAll(_priced.keys);

  Map<String, Object?> _trip(String path) {
    final id = path.split('/')[4];
    return booked.firstWhere((t) => t['tripId'] == id);
  }

  Iterable<Map<String, Object?>> get open =>
      booked.where((t) => t['status'] == 'requested');

  int _quotes = 0;
  final _used = <String>{};
  final _times = <String, Object?>{};

  /// How many repeats of a request the server knows find no network.
  int dropRepeats = 0;
  set dropNextRepeat(bool on) => dropRepeats = on ? 1 : 0;
  final _answers = <String, (String, Map<String, Object?>)>{};

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (request.method == 'GET' && path.startsWith('/api/v1/trips/')) {
      if (loseReads > 0) {
        loseReads--;
        throw http.ClientException('No network');
      }
      if (refuseRead case final status?) {
        refuseRead = null;
        return _json({
          'code': status == 404 ? 'not_found' : 'forbidden',
          'message': 'No (4).',
        }, status);
      }
      return _json(_trip(path));
    }
    if (path.endsWith('/cancel')) {
      final trip = _trip(path);
      trip['status'] = 'cancelled_by_rider';
      trip['version'] = (trip['version']! as int) + 1;
      return _json(trip);
    }
    if (path == '/api/v1/quotes') {
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            {
              'quoteId': _newQuote(body['scheduledAt']),
              'categoryId': category,
              'total': {'amountMinor': price, 'currency': 'SEK'},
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
    sent.add((key, request.body));
    if (loseRequests > 0 || (_answers.containsKey(key) && dropRepeats > 0)) {
      loseRequests > 0 ? loseRequests-- : dropRepeats--;
      final then = afterLost;
      afterLost = null;
      await then?.call();
      throw http.ClientException('No network');
    }
    if (busy > 0) {
      busy--;
      return _json({
        'code': 'unavailable',
        'reason': 'server_busy',
        'message': 'Try again in a moment.',
      }, 503);
    }
    keys.add(key);
    final stored = _answers[key];
    if (stored != null) {
      if (stored.$1 != '$path ${request.body}') {
        return _refuse('conflict', 'idempotency_key_reused');
      }
      return _json(stored.$2, change ? 200 : 201);
    }
    final quoteId = body['quoteId'] as String;
    if (_expired.contains(quoteId)) return _refuse('conflict', 'quote_expired');
    final Map<String, Object?> answer;
    if (change) {
      final trip = _trip(path);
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
      trip['scheduledAt'] = _times[quoteId];
      answer = {...trip};
    } else {
      if (refuse case final reason?) {
        refuse = null;
        return _refuse('conflict', reason);
      }
      if (!_used.add(quoteId)) return _refuse('conflict', 'quote_used');
      if (open.length >= 3) return _refuse('conflict', 'booked_rides_limit');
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
        'fare': {'amountMinor': _priced[quoteId], 'currency': 'SEK'},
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

  String _newQuote(Object? at) {
    final id = 'qte_${++_quotes}';
    _priced[id] = price;
    _times[id] = at;
    return id;
  }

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

ReservationController _app(
  _Server server, {
  DateTime Function()? now,
  TokenStore? tokens,
}) => ReservationController(
  store: ApiReservationRepository(
    api: ApiClient(
      client: server.client,
      env: _staging,
      tokens: tokens ?? _signedIn(),
    ),
    now: now,
  ),
);

const _trouble =
    "Movera is having trouble right now and couldn't confirm your booking. "
    'Check Upcoming rides before trying again.';

/// A phone with one rider signed in.
TokenStore _signedIn() {
  final tokens = MemoryTokenStore();
  unawaited(_signIn(tokens, 'rdr_a'));
  return tokens;
}

/// Signs [rider] in: a token with the server's `sub`.
Future<void> _signIn(TokenStore tokens, String rider, {int turn = 1}) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return tokens.save(
    access: '${part({'alg': 'none'})}.${part({'sub': rider, 't': turn})}.x',
    refresh: 'refresh-$rider',
  );
}

/// The rider taps and is told it failed.
Future<Object> _fails(Future<Object?> Function() tap) async {
  try {
    await tap();
  } catch (error) {
    return error;
  }
  fail('the tap was expected to fail');
}

ReservationDraft _draft({
  int hour = 8,
  double price = 204,
  String to = 'B',
  String? quote,
  String? brand,
}) => ReservationDraft(
  scheduledPickupAt: DateTime.utc(2026, 11, 5, hour),
  pickup: const ReservationPlace(label: 'A', lat: 59.3326, lng: 18.0649),
  destination: ReservationPlace(label: to, lat: 59.3143, lng: 18.0735),
  categoryId: 'economy',
  categoryName: 'Movera',
  categoryImage: '',
  price: price,
  agreedQuoteId: quote,
  paymentMethod: 'Cash',
  paymentBrand: brand,
);

Future<void> _settle(WidgetTester tester, [int steps = 40]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A later ride is booked once, also when the server's answer is lost. The
/// repeat is the first request again: same key, same body, no new price.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final tomorrow = StockholmSchedule.clampPickup(
    StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
  );

  Future<RideSelectionController> pumpScreen(
    WidgetTester tester,
    _Server server,
  ) async {
    final api = ApiClient(
      client: server.client,
      env: _staging,
      tokens: _signedIn(),
    );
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
          initialScheduledFor: tomorrow,
        ),
      ),
    );
    await _settle(tester);
    return selection;
  }

  Future<void> tapSchedule(WidgetTester tester) async {
    // The message covers the button for a few seconds.
    await _settle(tester, 80);
    final button = find.text('Schedule Movera').hitTestable();
    expect(button, findsOneWidget);
    await tester.tap(button);
    await _settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('real screen: one lost answer: one tap books one ride and the '
      'rider sees no error', (tester) async {
    final server = _Server()..loseAnswers = 1;
    await pumpScreen(tester, server);
    await tapSchedule(tester);
    final error = find.textContaining("wasn't confirmed").evaluate().length;
    await close(tester);
    expect(server.booked, hasLength(1));
    expect(server.booked.single['paymentMethod'], 'cash');
    expect(server.keys.toSet(), hasLength(1));
    expect(error, 0);
  });

  testWidgets('real screen: the answers stay lost, Schedule tapped again: '
      'one ride', (tester) async {
    final server = _Server()..loseAnswers = 1;
    await pumpScreen(tester, server);
    // The first answer is lost, then the network is gone for the repeat.
    server.dropNextRepeat = true;
    await tapSchedule(tester);
    expect(find.textContaining("wasn't confirmed"), findsOneWidget);
    await tapSchedule(tester);
    await close(tester);
    expect(server.booked, hasLength(1));
    expect(server.sent.toSet(), hasLength(1));
  });

  testWidgets('real screen: the time is changed after a booked-but-lost try: '
      'the booked ride opens, nothing new is booked', (tester) async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropNextRepeat = true;
    final selection = await pumpScreen(tester, server);
    await tapSchedule(tester);
    final first = server.booked.single['scheduledAt'];
    selection.scheduleFor(tomorrow.add(const Duration(hours: 1)));
    await _settle(tester);
    await tapSchedule(tester);
    final page = find.byType(UpcomingReservationPage).evaluate().length;
    final line = find
        .text(
          'Your earlier booking went through. Change it here if you need to.',
        )
        .hitTestable()
        .evaluate()
        .length;
    await tester.scrollUntilVisible(find.text('Edit reservation'), 200);
    final change = find.text('Edit reservation').evaluate().length;
    final list = find.byType(SelectRide).evaluate().length;
    await close(tester);
    expect(server.booked, hasLength(1));
    expect(server.booked.single['scheduledAt'], first);
    expect(page, 1);
    expect(line, 1);
    expect(change, 1);
    expect(list, 0);
  });

  test('three lost answers, four taps: one ride, one key, the same '
      'bytes', () async {
    final server = _Server()..loseAnswers = 1;
    final app = _app(server);
    // The answer and every repeat are lost, for three taps.
    server.dropRepeats = 5;
    for (var i = 0; i < 3; i++) {
      // The list was priced again between the taps: another quote id.
      await _fails(() => app.create(_draft(quote: 'qte_seen_$i')));
    }
    final ride = await app.create(_draft(quote: 'qte_seen_4'));
    expect(ride.reservationId, 'trp_1');
    expect(server.booked, hasLength(1));
    expect(server.sent, hasLength(7));
    expect(server.sent.toSet(), hasLength(1));
  });

  test('a success forgets: the same ride once more on purpose is a new '
      'booking', () async {
    final server = _Server();
    final app = _app(server);
    await app.create(_draft());
    await app.create(_draft());
    expect(server.booked, hasLength(2));
    expect(server.keys.toSet(), hasLength(2));
  });

  test('a refusal forgets and is not sent again by itself', () async {
    final server = _Server()..refuse = 'rider_debt_above_max';
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    expect(server.sent, hasLength(1));
    await app.create(_draft());
    expect(server.booked, hasLength(1));
    expect(server.sent.map((s) => s.$1).toSet(), hasLength(2));
    expect(server.sent.map((s) => s.$2).toSet(), hasLength(2));
  });

  test('503 while the first is still running is no answer yet: not repeated '
      'by itself, the next tap sends the same', () async {
    final server = _Server()..busy = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    expect(server.sent, hasLength(1));
    await app.create(_draft());
    expect(server.booked, hasLength(1));
    expect(server.sent.toSet(), hasLength(1));
  });

  test('never received and the price ran out: a clear refusal, then booked '
      'once at the new price', () async {
    final server = _Server()..loseRequests = 2;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server
      ..expirePrices()
      ..price = 20900;
    final refused = await _fails(() => app.create(_draft()));
    expect(refused, isA<ApiError>());
    expect((refused as ApiError).reason, 'quote_expired');
    final ride = await app.create(_draft(price: 209));
    expect(ride.price, 209);
    expect(server.booked, hasLength(1));
  });

  testWidgets('real screen: never received and the price rose: the new price '
      'is asked, then booked once', (tester) async {
    final server = _Server()..loseRequests = 2;
    await pumpScreen(tester, server);
    await tapSchedule(tester);
    expect(server.booked, isEmpty);
    server
      ..expirePrices()
      ..price = 20900;
    await tapSchedule(tester);
    expect(find.textContaining('209,00 kr'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('select-ride-price-accept')));
    await _settle(tester);
    await close(tester);
    expect(server.booked, hasLength(1));
    expect((server.booked.single['fare']! as Map)['amountMinor'], 20900);
  });

  test('a known key after the price ran out is still the first '
      'ride', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server.expirePrices();
    expect((await app.create(_draft())).reservationId, 'trp_1');
    expect(server.booked, hasLength(1));
  });

  for (final (name, changed) in [
    ('time', _draft(hour: 9)),
    ('place', _draft(to: 'C')),
  ]) {
    test('changed $name after a booked-but-lost try: the booked ride is '
        'shown, nothing is booked', () async {
      final server = _Server()
        ..loseAnswers = 1
        ..dropRepeats = 1;
      final app = _app(server);
      await _fails(() => app.create(_draft()));
      final error = await _fails(() => app.create(changed));
      expect(error, isA<EarlierRideBookedException>());
      expect(
        (error as EarlierRideBookedException).ride.scheduledPickupAt,
        DateTime.utc(2026, 11, 5, 8),
      );
      expect(app.byId('trp_1'), isNotNull);
      expect(server.booked, hasLength(1));
      // It is known now: the changed ride can be booked on purpose.
      await app.create(changed);
      expect(server.booked, hasLength(2));
    });
  }

  test('changed draft, the old request is refused: the changed ride is '
      'booked', () async {
    final server = _Server()..loseRequests = 2;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server.expirePrices();
    await app.create(_draft(hour: 9));
    expect(server.booked.map((t) => t['scheduledAt']), [
      '2026-11-05T09:00:00.000Z',
    ]);
  });

  test('changed draft, still no answer: nothing new is sent', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 3;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    final error = await _fails(() => app.create(_draft(hour: 9)));
    expect(error, isA<http.ClientException>());
    expect(server.booked, hasLength(1));
    expect(server.sent.toSet(), hasLength(1));
  });

  test('the rider found the ride in Upcoming rides and cancelled it: booking '
      'again is a new ride, never the cancelled one', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    await app.cancel('trp_1');
    final ride = await app.create(_draft());
    expect(ride.reservationId, 'trp_2');
    expect(ride.status, ReservationStatus.scheduled);
    expect(server.open, hasLength(1));
  });

  test('the check of the found ride has no network: no success is claimed '
      'and nothing new is booked', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1
      ..loseReads = 9;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    await _fails(() => app.create(_draft()));
    server.loseReads = 0;
    await app.create(_draft());
    expect(server.booked, hasLength(1));
  });

  for (final (name, next) in [
    ('same', _draft()),
    ('changed', _draft(hour: 9)),
  ]) {
    test('the found ride is gone (404), $name draft: a new ride is booked, '
        'the gone one is not shown', () async {
      final server = _Server()
        ..loseAnswers = 1
        ..dropRepeats = 1;
      final app = _app(server);
      await _fails(() => app.create(_draft()));
      server.refuseRead = 404;
      final ride = await app.create(next);
      expect(ride.reservationId, 'trp_2');
      expect(app.byId('trp_1'), isNull);
    });
  }

  test('the read of the found ride is refused: told, no success is claimed, '
      'nothing new is booked', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server.refuseRead = 403;
    final error = await _fails(() => app.create(_draft()));
    // Never "couldn't book this ride": it probably is booked.
    expect(reservationErrorMessage(error, ReservationAction.book), _trouble);
    expect(server.booked, hasLength(1));
    // The next tap asks again and finds the ride.
    expect((await app.create(_draft())).reservationId, 'trp_1');
    expect(server.booked, hasLength(1));
  });

  test('the read is refused again: the second one ends it with the server '
      'text, the next tap books normally', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server.refuseRead = 403;
    await _fails(() => app.create(_draft()));
    server.refuseRead = 403;
    final second = await _fails(() => app.create(_draft(hour: 9)));
    expect(reservationErrorMessage(second, ReservationAction.book), _trouble);
    expect(server.booked, hasLength(1));
    final keys = server.sent.map((s) => s.$1).toSet();
    await app.create(_draft(hour: 9));
    expect(server.booked, hasLength(2));
    expect(keys, isNot(contains(server.sent.last.$1)));
  });

  group('another account on the same phone', () {
    final patch = ReservationPatch(
      scheduledPickupAt: DateTime.utc(2026, 11, 5, 9),
      price: 204,
    );
    late MemoryTokenStore tokens;
    setUp(() async {
      tokens = MemoryTokenStore();
      await _signIn(tokens, 'rdr_a');
    });

    test('never sends the first one\'s booking', () async {
      final server = _Server()..loseRequests = 2;
      final app = _app(server, tokens: tokens);
      await _fails(() => app.create(_draft()));
      final first = server.sent.first;
      server.sent.clear();
      await _signIn(tokens, 'rdr_b');
      await app.create(_draft());
      expect(server.sent, hasLength(1));
      expect(server.sent.single.$1, isNot(first.$1));
      expect(server.sent.single.$2, isNot(first.$2));
    });

    test('never sends the first one\'s change', () async {
      final server = _Server();
      final app = _app(server, tokens: tokens);
      final ride = await app.create(_draft());
      server
        ..sent.clear()
        ..loseRequests = 2;
      await _fails(() => app.update(ride.reservationId, patch));
      final first = server.sent.first;
      server.sent.clear();
      await _signIn(tokens, 'rdr_b');
      await app.update(ride.reservationId, patch);
      expect(server.sent, hasLength(1));
      expect(server.sent.single.$1, isNot(first.$1));
      expect(server.sent.single.$2, isNot(first.$2));
    });

    test('signed in while the first request waits: it is not repeated by '
        'itself', () async {
      for (final edit in [false, true]) {
        await _signIn(tokens, 'rdr_a');
        final server = _Server();
        final app = _app(server, tokens: tokens);
        final ride = edit ? await app.create(_draft()) : null;
        server
          ..sent.clear()
          ..loseRequests = 1
          ..afterLost = () => _signIn(tokens, 'rdr_b');
        await _fails(
          () => ride == null
              ? app.create(_draft())
              : app.update(ride.reservationId, patch),
        );
        expect(server.sent, hasLength(1));
      }
    });

    test('an unknown account never matches: nothing is repeated', () async {
      final server = _Server()..loseRequests = 1;
      // A token that does not say whose it is.
      await tokens.save(access: 'opaque', refresh: 'opaque');
      final app = _app(server, tokens: tokens);
      await _fails(() => app.create(_draft()));
      expect(server.sent, hasLength(1));
      await app.create(_draft());
      expect(server.sent.map((s) => s.$1).toSet(), hasLength(2));
      server
        ..sent.clear()
        ..loseRequests = 1;
      await _fails(() => app.update('trp_1', patch));
      expect(server.sent, hasLength(1));
      await app.update('trp_1', patch);
      expect(server.sent.map((s) => s.$1).toSet(), hasLength(2));
    });

    test('a renewed token of the same account still finds the '
        'ride', () async {
      final server = _Server()
        ..loseAnswers = 1
        ..dropRepeats = 1;
      final app = _app(server, tokens: tokens);
      await _fails(() => app.create(_draft()));
      await _signIn(tokens, 'rdr_a', turn: 2);
      expect((await app.create(_draft())).reservationId, 'trp_1');
      expect(server.booked, hasLength(1));
    });
  });

  test('a draft with a method a later ride does not offer is refused before '
      'anything is sent; the kept request stays', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    server.sent.clear();
    final error = await _fails(() => app.create(_draft(brand: 'klarna')));
    expect(error, isA<UnknownPaymentMethodException>());
    expect(server.sent, isEmpty);
    expect((await app.create(_draft())).reservationId, 'trp_1');
    expect(server.booked, hasLength(1));
  });

  test('a 500 on that read never ends the kept request', () async {
    final server = _Server()
      ..loseAnswers = 1
      ..dropRepeats = 1;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    for (var i = 0; i < 3; i++) {
      server.refuseRead = 500;
      await _fails(() => app.create(_draft()));
    }
    expect((await app.create(_draft())).reservationId, 'trp_1');
    expect(server.booked, hasLength(1));
  });

  test('after 23 hours nothing is resent', () async {
    var now = DateTime.utc(2026, 11, 4, 8);
    for (final (age, keys) in [
      (const Duration(hours: 22, minutes: 59), 1),
      (const Duration(hours: 23), 2),
    ]) {
      final server = _Server()..loseRequests = 2;
      final app = _app(server, now: () => now);
      await _fails(() => app.create(_draft()));
      now = now.add(age);
      await app.create(_draft());
      expect(server.sent.map((s) => s.$1).toSet(), hasLength(keys));
      expect(server.booked, hasLength(1));
    }
  });

  test('sign-out forgets', () async {
    final server = _Server()..loseRequests = 2;
    final app = _app(server);
    await _fails(() => app.create(_draft()));
    app.clearLocal();
    await app.create(_draft());
    expect(server.sent.map((s) => s.$1).toSet(), hasLength(2));
  });

  group('edit time', () {
    final patch = ReservationPatch(
      scheduledPickupAt: DateTime.utc(2026, 11, 5, 9),
      price: 204,
    );

    test('answer lost, saved again: one change, the same bytes', () async {
      final server = _Server();
      final app = _app(server);
      final ride = await app.create(_draft());
      server
        ..sent.clear()
        ..loseAnswers = 1
        ..dropRepeats = 1;
      await _fails(() => app.update(ride.reservationId, patch));
      await app.update(ride.reservationId, patch);
      expect(server.changes, 1);
      expect(server.sent.toSet(), hasLength(1));
    });

    test('one lost answer: one tap, one change', () async {
      final server = _Server();
      final app = _app(server);
      final ride = await app.create(_draft());
      server.loseAnswers = 1;
      await app.update(ride.reservationId, patch);
      expect(server.changes, 1);
    });

    test('another change after a lost one is sent as its own', () async {
      final server = _Server();
      final app = _app(server);
      final ride = await app.create(_draft());
      server
        ..loseAnswers = 1
        ..dropRepeats = 1;
      await _fails(() => app.update(ride.reservationId, patch));
      await app.update(
        ride.reservationId,
        ReservationPatch(
          scheduledPickupAt: DateTime.utc(2026, 11, 5, 10),
          price: 204,
        ),
      );
      expect(server.changes, 2);
      expect(server.booked.single['scheduledAt'], '2026-11-05T10:00:00.000Z');
    });
  });
}
