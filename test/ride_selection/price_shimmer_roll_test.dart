import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_price_roll.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/price_shimmer.dart';
import 'package:movera_rider/shared/widgets/rolling_digits.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Rider job 7 idea 1 (owner "A shimmer + roll", Fable option b) on the
/// real Choose-your-ride screen: a shimmer until the server prices a ride,
/// then its digits roll; a slow re-quote fades the old price into the
/// shimmer, a quick one does not; a failure ends as today.
class _Quotes implements QuoteRepository {
  Duration delay = const Duration(milliseconds: 300);

  /// Per-ride waits (else [delay]).
  final Map<String, Duration> delays = {};
  int economyMinor = 28700;
  bool refuse = false;
  int calls = 0;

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
    final minor = rideType == 'economy' ? economyMinor : 99900;
    final refused = refuse;
    await Future<void>.delayed(delays[rideType] ?? delay);
    if (refused) {
      throw const ApiError(
        code: 'invalid_request',
        message: 'Refused.',
        statusCode: 400,
      );
    }
    return RideQuote(
      id: 'q_${rideType}_$calls',
      rideType: rideType,
      totalMinor: minor,
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      signedPayload: 'mock-api',
    );
  }
}

/// Stops at the booking request and keeps what it carried.
class _CaptureBooking extends BookingController {
  double? price;
  String? quoteId;
  String? rideType;
  int? quoteTotalMinor;
  int submits = 0;

  @override
  Future<String> submitFinding({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    required String paymentMethod,
    String? quoteId,
    String? quoteSignedPayload,
    DateTime? quoteExpiresAt,
    int? quoteTotalMinor,
    String quoteCurrency = 'SEK',
    String? rideTypeLabel,
    String? paymentMethodLabel,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    bool useWalletFirst = false,
    int walletAmountMinor = 0,
    String? agreedQuoteId,
    bool priceAccepted = false,
    Money? cardHoldShown,
  }) async {
    submits++;
    this.price = price;
    this.quoteId = quoteId;
    this.rideType = rideType;
    this.quoteTotalMinor = quoteTotalMinor;
    throw StateError('stop here');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppScope.instance.promotion.value = null;
  });
  tearDown(() => AppScope.instance.promotion.value = null);

  late _Quotes quotes;
  late RideSelectionController selection;

  String kr(int minor) => formatMoney(Money(minor, 'SEK'));
  final tile = find.byKey(const ValueKey('select-ride-tile-economy'));
  Finder inTile(Finder f) => find.descendant(of: tile, matching: f);
  Finder shimmer() => inTile(find.byType(PriceShimmer));

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    void Function(_Quotes quotes)? before,
    BookingController? booking,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    quotes = _Quotes();
    before?.call(quotes);
    selection = RideSelectionController(
      store: RideSelectionRepository(),
      quotes: quotes,
      flags: FeatureFlags(),
      currency: 'SEK',
    );
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Västberga',
          destinationAddress: 'Hornstull, Stockholm',
          pickupPosition: const LatLng(59.295, 18.006),
          destinationPosition: const LatLng(59.3157, 18.034),
          selection: selection,
          booking: booking,
        ),
      ),
    );
  }

  Future<void> frames(WidgetTester tester, int ms, {int step = 16}) async {
    for (var t = 0; t < ms; t += step) {
      await tester.pump(Duration(milliseconds: step));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  }

  /// A new round while the held price stays valid (as a catalog change
  /// starts one); the screen's rebuilds are the element's.
  Future<void> requote(WidgetTester tester) async {
    final screen = tester.element(find.byType(SelectRide));
    final round = selection.loadQuotes(
      generation: selection.beginQuotes(),
      pickup: 'Västberga',
      destination: 'Hornstull, Stockholm',
      onProgress: () {
        if (screen.mounted) screen.markNeedsBuild();
      },
    );
    // As _loadQuotes: one rebuild as the round starts, one as it ends.
    screen.markNeedsBuild();
    unawaited(
      round.then((_) {
        if (screen.mounted) screen.markNeedsBuild();
      }),
    );
  }

  testWidgets('before a quote: a shimmer as wide as the price, no price', (
    tester,
  ) async {
    await open(tester);
    var sawShimmer = false;
    for (var t = 0; t < 280; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      if (tile.evaluate().isEmpty) continue;
      // The list price (259 kr) is never on screen.
      expect(find.text(kr(25900)), findsNothing);
      expect(inTile(find.byType(RollingDigits)), findsNothing);
      if (shimmer().evaluate().isNotEmpty) sawShimmer = true;
    }
    expect(sawShimmer, isTrue);
    final pill = tester.getSize(shimmer());
    // As wide as the price in the tile's own price style (Roboto 16 now).
    final priceStyle = tester
        .widget<RidePriceRoll>(inTile(find.byType(RidePriceRoll)))
        .style;
    final painter = TextPainter(
      text: TextSpan(
        text: kr(25900),
        style: priceStyle.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(pill.width, closeTo(painter.width, painter.width * 0.35));
    // The round ends (the screen rebuilds once it is done): the digits
    // roll to the server's price.
    var rolled = false;
    for (var t = 0; t < 3000 && !rolled; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text(kr(25900)), findsNothing);
      rolled = inTile(find.byType(RollingDigitSlot)).evaluate().isNotEmpty;
    }
    expect(rolled, isTrue);
    await frames(tester, 500);
    expect(shimmer(), findsNothing);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    expect(find.text(kr(25900)), findsNothing);
    await close(tester);
  });

  testWidgets('a re-quote answered in 80 ms shows no shimmer on any frame', (
    tester,
  ) async {
    await open(tester);
    await frames(tester, 3000);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    quotes
      ..delay = const Duration(milliseconds: 80)
      ..economyMinor = 31100;
    await requote(tester);
    for (var t = 0; t < 1400; t += 8) {
      await tester.pump(const Duration(milliseconds: 8));
      expect(shimmer(), findsNothing);
    }
    expect(inTile(find.text(kr(31100))), findsOneWidget);
    await close(tester);
  });

  testWidgets('a re-quote answered in 600 ms keeps the old price until the '
      'answer, then only the changed digits roll', (tester) async {
    // Owner (after TestFlight 92): the last price stays while a price
    // refreshes (no fade to the shimmer, no blank digits).
    await open(tester);
    await frames(tester, 3000);
    final heightBefore = tester.getSize(tile).height;
    quotes
      ..delay = const Duration(milliseconds: 600)
      ..economyMinor = 31100;
    await requote(tester);
    await frames(tester, 190, step: 10);
    expect(shimmer(), findsNothing);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    // Booking during the re-quote reads the same price as today: the
    // held quote is still the one booked.
    expect(selection.quoteIsAvailable('economy'), isTrue);
    expect(selection.authoritativePriceFor('economy'), 287);
    expect(selection.priceFor('economy', 259), 287);
    await frames(tester, 300);
    expect(shimmer(), findsNothing);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    expect(tester.getSize(tile).height, heightBefore);
    // The round ends: 287,00 kr -> 311,00 kr, only three places move.
    var slots = <RollingDigitSlot>[];
    for (var t = 0; t < 6000 && slots.isEmpty; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getSize(tile).height, heightBefore);
      slots = tester
          .widgetList<RollingDigitSlot>(inTile(find.byType(RollingDigitSlot)))
          .toList();
    }
    expect(shimmer(), findsNothing);
    expect(slots, isNotEmpty);
    expect(
      slots.where((s) => s.moving).map((s) => '${s.from}${s.to}').toSet(),
      {'23', '81', '71'},
    );
    await frames(tester, 600);
    expect(inTile(find.text(kr(31100))), findsOneWidget);
    expect(tester.getSize(tile).height, heightBefore);
    // The price column stays within 30% of the width.
    final price = inTile(find.byType(RidePriceRoll));
    final column = find
        .ancestor(of: price, matching: find.byType(ConstrainedBox))
        .first;
    expect(tester.getSize(column).width, lessThanOrEqualTo(390 * 0.3));
    await close(tester);
  });

  testWidgets('the same price back: nothing rolls', (tester) async {
    await open(tester);
    await frames(tester, 3000);
    quotes.delay = const Duration(milliseconds: 600);
    await requote(tester);
    for (var t = 0; t < 4000; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(inTile(find.byType(RollingDigitSlot)), findsNothing);
    }
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    await close(tester);
  });

  testWidgets('a failed price ends as today: no price, no shimmer', (
    tester,
  ) async {
    await open(tester);
    quotes.refuse = true;
    // The first round is already asked; refuse its answers too.
    await frames(tester, 400);
    await frames(tester, 5000, step: 100);
    expect(shimmer(), findsNothing);
    expect(find.text(kr(25900)), findsNothing);
    await close(tester);
  });

  testWidgets('a timed-out round leaves no shimmer', (tester) async {
    await open(tester);
    quotes.delay = const Duration(minutes: 1);
    await frames(tester, 20000, step: 250);
    expect(shimmer(), findsNothing);
    await close(tester);
  });

  testWidgets('selecting a tile restarts nothing', (tester) async {
    await open(tester);
    await frames(tester, 3000);
    final other = find.byKey(const ValueKey('select-ride-tile-comfort'));
    if (other.evaluate().isNotEmpty) {
      await tester.tap(other, warnIfMissed: false);
    }
    await tester.tap(tile, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 16));
    expect(inTile(find.byType(RollingDigitSlot)), findsNothing);
    expect(shimmer(), findsNothing);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    await close(tester);
  });

  testWidgets('a round start rebuilds the price once, not every frame', (
    tester,
  ) async {
    await open(tester);
    await frames(tester, 3000);
    quotes.delay = const Duration(seconds: 3);
    final before = RidePriceRoll.debugBuilds;
    await requote(tester);
    await frames(tester, 1000);
    final tiles = tester.widgetList(find.byType(RidePriceRoll)).length;
    // A few rebuilds per tile (round start, fade, fade end, the screen's
    // own), not one per frame (about 60 in this second).
    expect(RidePriceRoll.debugBuilds - before, lessThanOrEqualTo(tiles * 8));
    await close(tester);
  });

  // Step 1c: each answered batch (3 rides at a time) shows at once.
  const batches = [
    ['economy', 'comfort', 'premium'],
    ['priority', 'xl', 'electric'],
    ['pet', 'van', 'wheelchair'],
    ['business', 'airport', 'child_seat'],
    ['women', 'delivery'],
  ];

  Finder tileOf(String id) => find.byKey(ValueKey('select-ride-tile-$id'));
  bool shimmering(String id) => find
      .descendant(of: tileOf(id), matching: find.byType(PriceShimmer))
      .evaluate()
      .isNotEmpty;
  bool rolling(String id) => find
      .descendant(of: tileOf(id), matching: find.byType(RollingDigits))
      .evaluate()
      .isNotEmpty;

  testWidgets('1c: rides answering at 100, 400 and 900 ms each roll on '
      'their own answer', (tester) async {
    // Batches run one after the other: waits of 100, 300 and 500 ms
    // answer the first ride of each at 100, 400 and 900 ms.
    final waits = [100, 300, 500, 0, 0];
    await open(
      tester,
      size: const Size(390, 2400),
      before: (q) {
        for (var b = 0; b < batches.length; b++) {
          for (final id in batches[b]) {
            q.delays[id] = Duration(milliseconds: waits[b]);
          }
        }
      },
    );
    // The sheet fully open, so the third batch's tile is built.
    await tester.pump(const Duration(milliseconds: 20));
    await tester.drag(
      find.byKey(const ValueKey('select-ride-sheet-handle')),
      const Offset(0, -2000),
    );
    // Wait for the round to start (the stops are looked up first).
    final start = <String, int>{};
    final rolled = <String, int>{};
    const watch = ['economy', 'priority', 'pet'];
    var t = 0;
    var started = -1;
    while (t < 3000) {
      await tester.pump(const Duration(milliseconds: 10));
      t += 10;
      if (started < 0 && selection.isQuoting('economy')) started = t;
      for (final id in watch) {
        if (tileOf(id).evaluate().isEmpty) continue;
        start.putIfAbsent(id, () => t);
        if (selection.authoritativePriceFor(id) != null) {
          start['answered-$id'] ??= t;
        }
        if (rolling(id) && !shimmering(id)) rolled.putIfAbsent(id, () => t);
      }
    }
    expect(started, greaterThanOrEqualTo(0));
    for (final id in watch) {
      final answered = start['answered-$id'];
      expect(answered, isNotNull, reason: "$id answered; tiles: $start");
      expect(rolled[id], isNotNull, reason: id);
      // Within one frame of its own answer.
      expect(rolled[id]! - answered!, lessThanOrEqualTo(20), reason: id);
    }
    expect(rolled['economy']! < rolled['priority']!, isTrue);
    expect(rolled['priority']! < rolled['pet']!, isTrue);
    await close(tester);
  });

  testWidgets('1c: a re-quote with a fast and a slow ride: neither '
      'shimmers, the slow one keeps its price and rolls on its own answer', (
    tester,
  ) async {
    // Owner (after TestFlight 92): the last price stays while it refreshes.
    await open(tester, size: const Size(390, 2400));
    await frames(tester, 3000);
    quotes.economyMinor = 31100;
    for (var b = 0; b < batches.length; b++) {
      for (final id in batches[b]) {
        quotes.delays[id] = Duration(milliseconds: b == 0 ? 50 : 600);
      }
    }
    await requote(tester);
    var answered = -1;
    for (var t = 10; t <= 2000; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      expect(shimmering('economy'), isFalse, reason: 'at $t ms');
      expect(shimmering('priority'), isFalse, reason: 'at $t ms');
      if (answered < 0 && !selection.isQuoting('priority')) answered = t;
    }
    expect(answered, greaterThan(500));
    await frames(tester, 600);
    expect(inTile(find.text(kr(31100))), findsOneWidget);
    await close(tester);
  });

  testWidgets('1c: a tile rebuilds at most once per answered batch', (
    tester,
  ) async {
    await open(tester);
    await frames(tester, 3000);
    quotes.delay = const Duration(milliseconds: 200);
    final before = RidePriceRoll.debugBuilds;
    await requote(tester);
    await frames(tester, 1500);
    // Every price on the screen, built or kept offstage.
    final tiles = tester
        .widgetList(find.byType(RidePriceRoll, skipOffstage: false))
        .length;
    // Per price: the round start, one per answered batch (5), the round's
    // end, and three spare: never one per
    // frame (~94 frames here).
    expect(
      RidePriceRoll.debugBuilds - before,
      lessThanOrEqualTo(tiles * (1 + batches.length + 1 + 2 + 1)),
    );
    await close(tester);
  });

  for (final low in [false, true]) {
    testWidgets('a car further down is tapped, the sheet closed '
        '(${low ? 'low' : 'middle'} stop), Book: that car is booked, at its '
        'own price', (tester) async {
      final booking = _CaptureBooking();
      await open(tester, booking: booking);
      await frames(tester, 3000);
      final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
      await tester.tap(handle); // full
      await frames(tester, 800);
      await tester.tap(find.byKey(const ValueKey('select-ride-tile-xl')).first);
      await frames(tester, 800);
      expect(selection.selectedRideId, 'xl');
      await tester.tap(handle); // middle: it was pushed on the way
      await frames(tester, 800);
      if (low) {
        await tester.fling(handle, const Offset(0, 200), 2000);
        await frames(tester, 1200);
      }
      expect(selection.selectedRideId, 'xl', reason: 'no slide chooses');
      quotes.delay = const Duration(milliseconds: 50);
      await tester.tap(find.byKey(const ValueKey('select-ride-book')));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SetPickupPage), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(booking.submits, 1);
      expect(booking.rideType, 'xl');
      expect(booking.price, 999);
      expect(booking.quoteTotalMinor, 99900);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await close(tester);
    });
  }

  testWidgets('a real tap on Book while the tile refreshes on a re-quote '
      'books the held quote, as on main', (tester) async {
    final booking = _CaptureBooking();
    await open(tester, booking: booking);
    await frames(tester, 3000);
    final heldId = selection.quoteIds['economy'];
    expect(heldId, isNotNull);
    quotes
      ..delay = const Duration(seconds: 5)
      ..economyMinor = 31100;
    await requote(tester);
    await frames(tester, 300);
    // The tile keeps the held price while it refreshes.
    expect(shimmer(), findsNothing);
    expect(inTile(find.text(kr(28700))), findsOneWidget);
    // Set pickup prices the pin itself; it answers at once.
    quotes.delay = const Duration(milliseconds: 50);
    await tester.tap(find.byKey(const ValueKey('select-ride-book')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SetPickupPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The same request main sends for this tap (checked on main
    // fa7c8e45: q_economy_3, 287, 28700): the held quote.
    expect(booking.submits, 1);
    expect(booking.quoteId, heldId);
    expect(booking.price, 287);
    expect(booking.quoteTotalMinor, 28700);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await close(tester);
  });
}
