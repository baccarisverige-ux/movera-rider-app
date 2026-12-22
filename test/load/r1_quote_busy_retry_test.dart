import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// R1 (fix plan 2026-11-13; owner 12:22 UTC "Yes, with screenshots
/// (Rec.)"; contract `fastDispatch.clients`): Select ride asks for its
/// prices again after 503 / 429 / a timeout: Retry-After (2 s), doubling up
/// to 30 s, ±20 %, at most 5 retries, then a "Try again" button. A late
/// answer is picked up without a second request.
///
/// The server under load (G34: 33-65 % of riders got no price): while
/// [busy] every quote answers `503 unavailable, reason server_busy,
/// Retry-After 2` (server src/http/shed.ts:72-75), then every ride costs
/// 412 kr.
class _BusyQuotes implements QuoteRepository {
  _BusyQuotes({this.retryAfter = const Duration(seconds: 2), this.priced});

  /// While true every quote is refused busy.
  bool busy = true;
  int calls = 0;

  /// The server's Retry-After on each busy answer.
  final Duration retryAfter;

  /// A category that is always priced (the others follow [busy]).
  final String? priced;

  /// Calls per category.
  final Map<String, int> callsFor = {};

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async {
    calls++;
    callsFor[rideType] = (callsFor[rideType] ?? 0) + 1;
    if (busy && rideType != priced) {
      throw ApiError(
        code: 'unavailable',
        reason: 'server_busy',
        message: 'The server is busy. Try again in a moment.',
        statusCode: 503,
        retryAfter: retryAfter,
      );
    }
    return RideQuote(
      id: 'q-$rideType-$calls',
      rideType: rideType,
      totalMinor: 41200,
      currency: 'SEK',
      expiresAt: ServerClock.now().add(const Duration(minutes: 5)),
      signedPayload: 'signature',
    );
  }
}

/// A contract `POST /quotes` answer with every seed category, economy
/// 129 kr.
Map<String, dynamic> _quoteList() => {
  'quotes': [
    for (final (i, id) in CategoryIds.seed.indexed)
      {
        'quoteId': 'qte_$id',
        'categoryId': id,
        'total': {'amountMinor': 12900 + i * 1000, 'currency': 'SEK'},
        'fareLines': <Object>[],
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
        'pickup': {
          'address': 'Klockarvägen 37',
          'lat': 59.3293,
          'lng': 18.0686,
        },
        'dropoff': {
          'address': 'Arlanda Airport',
          'lat': 59.6519,
          'lng': 17.9186,
        },
        'stops': <Object>[],
        'surgeMultiplier': 1,
        'pickupAt': null,
      },
  ],
  'zoneId': 'Z001',
  'serverTime': DateTime.now().toUtc().toIso8601String(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppScope.instance.promotion.value = null;
  });
  tearDown(() => AppScope.instance.promotion.value = null);

  Future<RideSelectionController> open(
    WidgetTester tester,
    QuoteRepository quotes,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selection = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: quotes,
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Arlanda Airport',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.6519, 17.9186),
          selection: selection,
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return selection;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  }

  /// Pumps [total] in 100 ms steps.
  Future<void> frames(WidgetTester tester, Duration total) async {
    for (
      var t = Duration.zero;
      t < total;
      t += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final retryButton = find.byKey(const ValueKey('select-ride-quotes-retry'));

  testWidgets('fastDispatch.clients: a 503 server_busy round of prices is '
      'asked again by itself after Retry-After, and the prices show', (
    tester,
  ) async {
    // Every price asked while the screen opens is refused busy; the server
    // is fine again 0.5 s later.
    final quotes = _BusyQuotes();
    await open(tester, quotes);
    await tester.pump(const Duration(milliseconds: 500));
    quotes.busy = false;
    final firstRound = quotes.calls;
    expect(firstRound, greaterThan(0));
    expect(find.text('412,00 kr'), findsNothing);

    // The server said "Retry-After 2"; the app waits that (and at most a
    // short backoff) and asks again without any tap.
    await tester.pump(const Duration(seconds: 4));
    await frames(tester, const Duration(milliseconds: 500));
    expect(quotes.calls, greaterThan(firstRound), reason: 'asked again');
    expect(find.text('412,00 kr'), findsWidgets);
    expect(retryButton, findsNothing);
    await close(tester);
  });

  testWidgets('a server that stays busy is not asked in a loop: at most 5 '
      'retries, spread out, then "Try again"', (tester) async {
    final quotes = _BusyQuotes();
    await open(tester, quotes);
    // Our own clock in 100 ms steps: when a burst of quote calls starts.
    final bursts = <int>[0];
    var seen = quotes.calls;
    var lastCall = 0;
    for (var t = 100; t <= 100000; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
      if (quotes.calls != seen) {
        seen = quotes.calls;
        // A new burst when the last call was more than 0.5 s ago.
        if (t - lastCall > 500) bursts.add(t);
        lastCall = t;
      }
    }
    final gaps = [
      for (var i = 1; i < bursts.length; i++) bursts[i] - bursts[i - 1],
    ];
    // bursts[0] is this loop's start, not a round: the first round ran
    // while the screen opened (~0.5 s before), so the first gap is short
    // by that much. Between retries: never sooner than Retry-After (2 s).
    expect(
      gaps.skip(1).where((g) => g < 2000),
      isEmpty,
      reason: 'bursts at $bursts ms',
    );
    // Owner: at most 5 tries. Exactly 5 automatic retry rounds, then
    // nothing in the last half minute: it gave up.
    expect(bursts.length - 1, 5, reason: 'bursts at $bursts ms');
    // Each wait follows its own rule: 2, 4, 8, 16, then 30 s, ±20 % (at most
    // 0.5 s more for the round itself). The sum alone can reach 72 s when
    // every wait is long, so a limit of 70 s on it was red now and then.
    for (final (i, seconds) in const [2, 4, 8, 16, 30].indexed) {
      expect(
        gaps[i],
        lessThanOrEqualTo(seconds * 1200 + 500),
        reason: 'wait ${i + 1}, bursts at $bursts ms',
      );
      if (i > 0) {
        expect(
          gaps[i],
          greaterThanOrEqualTo(seconds * 800),
          reason: 'wait ${i + 1}, bursts at $bursts ms',
        );
      }
    }
    final stopped = quotes.calls;
    await tester.pump(const Duration(minutes: 2));
    expect(quotes.calls, stopped, reason: 'no retry after giving up');

    expect(retryButton, findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(retryButton);
    await tester.pump(const Duration(milliseconds: 300));
    expect(quotes.calls, greaterThan(stopped));
    await close(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (owner 2026-12-07): no promotion line on the
  // sheet; the promo is a band shown only with a quote discount (none
  // here). "Try again" sits in the handle row and works.
  testWidgets('with a promotion, "Try again" is still there and works; '
      'no band without a quote discount', (tester) async {
    AppScope.instance.promotion.value = const RiderPromotion(
      id: 'promo-1',
      title: 'Welcome',
      percentOff: 20,
      ridesLeft: 3,
      ridesTotal: 3,
    );
    final quotes = _BusyQuotes();
    await open(tester, quotes);
    expect(
      find.byKey(const ValueKey('select-ride-promotion-line')),
      findsNothing,
    );
    await frames(tester, const Duration(seconds: 100));
    final stopped = quotes.calls;
    expect(retryButton, findsOneWidget);
    expect(
      find.byKey(const ValueKey('select-ride-promotion-line')),
      findsNothing,
    );
    expect(retryButton.hitTestable(), findsOneWidget);
    await tester.tap(retryButton);
    await tester.pump(const Duration(milliseconds: 300));
    expect(quotes.calls, greaterThan(stopped));
    // The tap asked again; it did not open the promotion's details.
    expect(find.byType(BottomSheet), findsNothing);
    await close(tester);
  });

  testWidgets('a late answer (after the 8 s cut) is picked up by the retry '
      'without a second POST /quotes', (tester) async {
    var posts = 0;
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.movera.test',
      ),
      client: MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/quotes') {
          posts++;
          // Busy pool: the answer comes after 9 s, past the screen's 8 s.
          await Future<void>.delayed(const Duration(seconds: 9));
          return http.Response(
            jsonEncode(_quoteList()),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'code': 'X'}), 500);
      }),
    );
    await open(tester, ApiQuoteRepository(api: api));
    await frames(tester, const Duration(seconds: 7));
    expect(find.text('129,00 kr'), findsNothing);
    // The first categories are cut at 8 s; the answer lands at 9 s; the
    // retry (2 s ± 20 % after the round) reads it from the same request.
    await frames(tester, const Duration(seconds: 8));
    expect(find.text('129,00 kr'), findsWidgets);
    expect(posts, 1, reason: 'one request, its late answer reused');
    expect(retryButton, findsNothing);
    await close(tester);
  });

  testWidgets('a "Retry-After: 3600" does not hold the prices for an hour: '
      'the wait is capped at 30 s, the 5 retries run, then "Try again"', (
    tester,
  ) async {
    final quotes = _BusyQuotes(retryAfter: const Duration(seconds: 3600));
    await open(tester, quotes);
    final first = quotes.calls;
    // 5 retries at most 30 s apart: all done within 160 s.
    await frames(tester, const Duration(seconds: 160));
    expect(quotes.calls, greaterThan(first), reason: 'asked again');
    expect(retryButton, findsOneWidget);
    await close(tester);
  });

  testWidgets('a retry that fell due during a booking runs when the booking '
      'lock is released', (tester) async {
    // Movera (economy) is priced, the other rides are refused busy, so a
    // retry round is due about 2 s after the first one.
    final quotes = _BusyQuotes(priced: 'economy');
    await open(tester, quotes);
    // Job 7 idea 1: the price rolls in (420 ms) before it reads as text.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('412,00 kr'), findsWidgets);
    // Book at once: Set pickup opens; the retry falls due under it.
    await tester.tap(find.byKey(const ValueKey('select-ride-book')));
    await frames(tester, const Duration(seconds: 6));
    tester.takeException();
    final busyCalls = quotes.callsFor['comfort'] ?? 0;
    // Back from Set pickup without booking: the lock is released.
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.pop();
    await frames(tester, const Duration(seconds: 1));
    tester.takeException();
    expect(
      quotes.callsFor['comfort'] ?? 0,
      greaterThan(busyCalls),
      reason: 'the missed retry runs on release',
    );
    await close(tester);
  });
}
