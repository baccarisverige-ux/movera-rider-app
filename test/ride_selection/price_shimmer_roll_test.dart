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
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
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
    await Future<void>.delayed(delay);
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

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    quotes = _Quotes();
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
    final round = selection.loadQuotes(
      generation: selection.beginQuotes(),
      pickup: 'Västberga',
      destination: 'Hornstull, Stockholm',
    );
    final screen = tester.element(find.byType(SelectRide));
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
    final painter = TextPainter(
      text: TextSpan(
        text: kr(25900),
        style: GoogleFonts.poppins(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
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

  testWidgets('a re-quote answered in 600 ms fades to shimmer after 150 ms, '
      'then only the changed digits roll', (tester) async {
    await open(tester);
    await frames(tester, 3000);
    final heightBefore = tester.getSize(tile).height;
    quotes
      ..delay = const Duration(milliseconds: 600)
      ..economyMinor = 31100;
    await requote(tester);
    await frames(tester, 130, step: 10);
    expect(shimmer(), findsNothing);
    await frames(tester, 60, step: 10);
    expect(shimmer(), findsOneWidget);
    // Booking during the re-quote reads the same price as today: the
    // held quote is still the one booked.
    expect(selection.quoteIsAvailable('economy'), isTrue);
    expect(selection.authoritativePriceFor('economy'), 287);
    expect(selection.priceFor('economy', 259), 287);
    await frames(tester, 300);
    expect(shimmer(), findsOneWidget);
    expect(find.text(kr(28700)), findsNothing);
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
}
