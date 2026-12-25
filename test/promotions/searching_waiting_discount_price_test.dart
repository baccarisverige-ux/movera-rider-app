// PROMOTIONS price (contract 0.18.213): once the trip exists, the searching
// and the waiting screens show what the rider pays, the trip's fare less
// its own Movera-paid discount fare line; without one they are as before.
// "Search again" compares what the rider pays (like with like): a discount
// that is gone is a rise the rider is asked about; a 409
// `discount_not_available` books nothing, tells the rider, prices the route
// again and asks the new price. Driven on the real Finding drivers and
// Waiting for driver screens (as test/price_updated cases 5 and 6).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';
import 'promo_kit.dart';

const _pickup = LatLng(59.3326, 18.0649);
const _dropoff = LatLng(59.2411, 17.6031);
const _card = 'card:demo-visa-4242';

final _dialog = find.byKey(const ValueKey('rebook-price-updated'));
final _accept = find.byKey(const ValueKey('rebook-price-accept'));

/// A server quote: total [promoFull]; with [promotion] the applied discount.
RideQuote _quote(String id, {required bool promotion}) => RideQuote(
  id: id,
  rideType: 'economy',
  totalMinor: promoFull,
  currency: 'SEK',
  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  serverHeld: true,
  appliedDiscount: promotion
      ? const AppliedDiscount(
          source: DiscountSource.promotion,
          id: 'prm_x',
          amount: Money(promoOff, 'SEK'),
          percentOff: 20,
        )
      : null,
);

/// Hands out [quotes] in order (the last one again after that) and records
/// each booking; the first is refused with 409 `discount_not_available`
/// when [refuseFirst]. Every other booking stops there (the new search is
/// not under test).
class _Booking extends BookingController {
  _Booking(this.quotes, {this.refuseFirst = false, this.askFirstFresh});

  final List<RideQuote> quotes;
  bool refuseFirst;

  /// The first booking answers 409 `price_changed_ask` with this fresh
  /// total (a full total, as the server sends it).
  int? askFirstFresh;
  int quotesAsked = 0;
  final List<String?> quoteIds = [];
  final List<int?> totals = [];
  final List<double> prices = [];
  final List<bool> accepted = [];

  @override
  Future<RideQuote> freshQuote({
    required String rideType,
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    List<RouteStop> stops = const <RouteStop>[],
    String? paymentMethod,
  }) async {
    final index = quotesAsked < quotes.length ? quotesAsked : quotes.length - 1;
    quotesAsked++;
    return quotes[index];
  }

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
    quoteIds.add(quoteId);
    totals.add(quoteTotalMinor);
    prices.add(price);
    accepted.add(priceAccepted);
    if (refuseFirst) {
      refuseFirst = false;
      throw ApiError(
        code: 'conflict',
        message: 'The discount is no longer available.',
        statusCode: 409,
        reason: 'discount_not_available',
      );
    }
    final ask = askFirstFresh;
    if (ask != null) {
      askFirstFresh = null;
      throw ApiError(
        code: 'conflict',
        message: 'The price went up.',
        statusCode: 409,
        reason: 'price_changed_ask',
        details: ['fresh:$ask SEK', 'agreed:$promoFull SEK'],
      );
    }
    throw StateError('stop here');
  }
}

Widget _app(GlobalKey<NavigatorState> nav) => framed(
  ScreenUtilInit(
    designSize: const Size(393, 852),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (_, _) => MaterialApp(
      navigatorKey: nav,
      locale: const Locale(testLang),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      debugShowCheckedModeBanner: false,
      theme: moveraTheme(),
      home: const Scaffold(body: Center(child: Text('home'))),
    ),
  ),
);

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  int max = 120,
}) async {
  for (var i = 0; i < max && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _expectAsked(int minor) {
  expect(find.byType(PriceUpdatedDialog), findsOneWidget);
  expect(
    find.descendant(
      of: _dialog,
      matching: find.text(
        L10n.current.bookCategoryForPrice('Movera', kr(minor)),
      ),
    ),
    findsOneWidget,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use(testLang);
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    useBlankMaps();
  });

  void resetSession() {
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..bookedCategoryId = null
      ..bookedPaymentMethodId = null;
  }

  group('searching screen', () {
    late InProcessMockClient server;

    /// Finding drivers for a trip of fare 250 kr with [discountMinor] off.
    /// With [ended] the server has ended the search ("No driver found").
    Future<FindingDriverController> searching(
      WidgetTester tester, {
      required int discountMinor,
      _Booking? booking,
      bool ended = false,
      String brand = 'cash',
    }) async {
      phone(tester);
      server = InProcessMockClient(
        searchExpiresAfter: ended ? Duration.zero : const Duration(days: 1),
      );
      final api = ApiClient(client: server);
      final realtime = MockRideRealtime(
        assignAfter: const Duration(days: 1),
        api: api,
      );
      addTearDown(realtime.dispose);
      resetSession();
      const id = 'promo-search';
      server.rides[id] = {
        'id': id,
        'status': 'findingDriver',
        'version': 1,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'searchStartedAt': DateTime.now()
            .toUtc()
            .subtract(const Duration(minutes: 4))
            .toIso8601String(),
        'categoryId': 'economy',
        'paymentMethodId': brand,
      };
      AppScope.instance.ride
        ..rideId = id
        ..status = RideStatus.findingDriver
        ..authoritativeVersion = 1
        ..bookedCategoryId = 'economy'
        ..bookedPaymentMethodId = brand
        ..bookedQuoteId = 'qte_seen';
      final controller = FindingDriverController(realtime: realtime, api: api);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(_app(nav));
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Sergels torg 1, Stockholm',
            destinationAddress: 'Klockarvägen 37, Södertälje',
            pickupPosition: _pickup,
            destinationPosition: _dropoff,
            rideType: 'Movera',
            // The trip's fare stays the full fare.
            price: promoFull / 100,
            moveraDiscountMinor: discountMinor,
            currency: 'SEK',
            paymentMethod: brand == 'cash' ? 'Betala i bilen' : brand,
            paymentMethodId: brand == 'cash' ? null : brand,
            realtime: realtime,
            searchStartedAt: DateTime.now(),
            controller: controller,
            booking: booking,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (ended) {
        unawaited(controller.checkServerSearchState());
        await _pumpUntil(
          tester,
          () => find.text(L10n.current.searchAgain).evaluate().isNotEmpty,
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(L10n.current.searchAgain), findsOneWidget);
        server.rides.clear();
      }
      return controller;
    }

    Future<void> searchAgain(WidgetTester tester, _Booking booking) async {
      await tester.tap(find.text(L10n.current.searchAgain));
      await _pumpUntil(
        tester,
        () => _dialog.evaluate().isNotEmpty || booking.quoteIds.isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> rideDetails(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('search-more-menu')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('ride-details-price')), findsOneWidget);
    }

    testWidgets('with the trip\'s discount: Ride details shows fare - '
        'discount; the fare the server counts from stays full', (tester) async {
      final controller = await searching(tester, discountMinor: promoOff);
      // Owner 2026-12-23 (decision 295): the price is in Ride details.
      await rideDetails(tester);
      expect(find.text(kr(promoFull - promoOff)), findsOneWidget);
      expect(find.textContaining(kr(promoFull)), findsNothing);
      expect(controller.currentPrice, promoFull / 100);
      expect(controller.payPrice, (promoFull - promoOff) / 100);
      expect(controller.moveraDiscountMinor, promoOff);
      await shot(tester, 'promo-searching-discount');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('without a discount: the fare, as before', (tester) async {
      final controller = await searching(tester, discountMinor: 0);
      await rideDetails(tester);
      expect(find.text(kr(promoFull)), findsOneWidget);
      expect(find.textContaining(kr(promoFull - promoOff)), findsNothing);
      expect(controller.payPrice, controller.currentPrice);
      expect(controller.moveraDiscountMinor, 0);
      await shot(tester, 'promo-searching-plain');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, the discount is gone (same total): a rise, '
        'the rider is asked 250 kr before anything is booked', (tester) async {
      final booking = _Booking([_quote('q_plain', promotion: false)]);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
      );
      await searchAgain(tester, booking);
      _expectAsked(promoFull);
      expect(booking.quoteIds, isEmpty);
      expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
      await tester.tap(_accept);
      await _pumpUntil(tester, () => booking.quoteIds.isNotEmpty);
      expect(booking.quoteIds, ['q_plain']);
      expect(booking.totals, [promoFull]);
      expect(booking.accepted, [true]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again with a card, the discount is gone: asked 250 kr '
        'and the card is not blamed (L-OFFER-LOST-BY-METHOD)', (tester) async {
      final booking = _Booking([_quote('q_plain', promotion: false)]);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
        brand: _card,
      );
      await searchAgain(tester, booking);
      expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
      _expectAsked(promoFull);
      expect(booking.quoteIds, isEmpty);
      await tester.tap(_accept);
      await _pumpUntil(tester, () => booking.quoteIds.isNotEmpty);
      expect(booking.quoteIds, ['q_plain']);
      expect(booking.accepted, [true]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again with a card, no discount before: only the '
        'usual question, no word about an offer', (tester) async {
      final booking = _Booking([_quote('q_plain', promotion: false)]);
      await searching(
        tester,
        discountMinor: 0,
        booking: booking,
        ended: true,
        brand: _card,
      );
      await searchAgain(tester, booking);
      expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
      expect(find.byType(PriceUpdatedDialog), findsNothing);
      expect(booking.quoteIds, ['q_plain']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, the same discount: no question (like with '
        'like), booked on the server\'s quote', (tester) async {
      final booking = _Booking([_quote('q_promo', promotion: true)]);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
      );
      await searchAgain(tester, booking);
      expect(find.byType(PriceUpdatedDialog), findsNothing);
      expect(booking.quoteIds, ['q_promo']);
      // The booking names the quote's own total (the full price).
      expect(booking.totals, [promoFull]);
      expect(booking.prices, [promoFull / 100]);
      expect(booking.accepted, [false]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, a discount appeared: not a rise, no question', (
      tester,
    ) async {
      final booking = _Booking([_quote('q_promo', promotion: true)]);
      await searching(tester, discountMinor: 0, booking: booking, ended: true);
      await searchAgain(tester, booking);
      expect(find.byType(PriceUpdatedDialog), findsNothing);
      expect(booking.quoteIds, ['q_promo']);
      expect(booking.accepted, [false]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('409 price_changed_ask: the server\'s fresh amount is a full '
        'total; for the quote booked the rider is asked what they pay '
        '(200 kr), not the full 250 kr', (tester) async {
      final booking = _Booking([
        _quote('q_promo', promotion: true),
      ], askFirstFresh: promoFull);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
      );
      await tester.tap(find.text(L10n.current.searchAgain));
      await _pumpUntil(tester, () => _dialog.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      expect(booking.quoteIds, ['q_promo']);
      _expectAsked(promoFull - promoOff);
      await tester.tap(_accept);
      await _pumpUntil(tester, () => booking.quoteIds.length > 1);
      expect(booking.quoteIds, ['q_promo', 'q_promo']);
      expect(booking.accepted, [false, true]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('409 price_changed_ask with another amount than the quote\'s '
        'total: shown as the server sent it (never less)', (tester) async {
      final booking = _Booking([
        _quote('q_promo', promotion: true),
      ], askFirstFresh: 27000);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
      );
      await tester.tap(find.text(L10n.current.searchAgain));
      await _pumpUntil(tester, () => _dialog.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      _expectAsked(27000);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, 409 discount_not_available: nothing booked, '
        'the rider is told, the route is priced again and the new price is '
        'asked; a yes books the new quote', (tester) async {
      final booking = _Booking([
        _quote('q_promo', promotion: true),
        _quote('q_plain', promotion: false),
      ], refuseFirst: true);
      await searching(
        tester,
        discountMinor: promoOff,
        booking: booking,
        ended: true,
      );
      await tester.tap(find.text(L10n.current.searchAgain));
      await _pumpUntil(tester, () => _dialog.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      // The refused booking named the promotion quote; nothing was booked.
      expect(booking.quoteIds, ['q_promo']);
      expect(booking.quotesAsked, 2);
      expect(find.text(L10n.current.promotionOfferEnded), findsOneWidget);
      _expectAsked(promoFull);
      await shot(tester, 'promo-searching-offer-ended');
      await tester.tap(_accept);
      await _pumpUntil(tester, () => booking.quoteIds.length > 1);
      expect(booking.quoteIds, ['q_promo', 'q_plain']);
      expect(booking.accepted, [false, true]);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('waiting screen (driver assigned, before boarding)', () {
    Future<MockRideRealtime> waiting(
      WidgetTester tester, {
      required int discountMinor,
      _Booking? booking,
      String brand = 'cash',
    }) async {
      phone(tester);
      RideSnapshotStore.epoch = 0;
      AppScope.instance.ride
        ..rideId = null
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..restoreFromBackend(RideStatus.idle);
      final rideId = 'promo-wait-$discountMinor-${booking.hashCode}';
      await RideSnapshotStore.save(
        RideSnapshot(
          status: RideStatus.driverAssigned,
          savedAt: DateTime.now(),
          pickupAddress: 'Sergels torg 1, Stockholm',
          destinationAddress: 'Klockarvägen 37, Södertälje',
          pickupLat: _pickup.latitude,
          pickupLng: _pickup.longitude,
          destinationLat: _dropoff.latitude,
          destinationLng: _dropoff.longitude,
          rideType: 'Movera',
          price: promoFull / 100,
          moveraDiscountMinor: discountMinor,
          paymentMethod: brand == 'cash' ? 'Betala i bilen' : brand,
          paymentMethodId: brand == 'cash' ? null : brand,
          rideId: rideId,
        ),
      );
      AppScope.instance.ride
        ..restoreFromBackend(RideStatus.driverAssigned, id: rideId)
        ..bookedCategoryId = 'economy'
        ..bookedPaymentMethodId = brand;
      await tester.pumpWidget(_app(moveraNavigatorKey));
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => WaitingForDriver(
            pickupAddress: 'Sergels torg 1, Stockholm',
            destinationAddress: 'Klockarvägen 37, Södertälje',
            pickupPosition: _pickup,
            destinationPosition: _dropoff,
            rideType: 'Movera',
            price: promoFull / 100,
            moveraDiscountMinor: discountMinor,
            currency: 'SEK',
            paymentMethod: brand == 'cash' ? 'Betala i bilen' : brand,
            categoryId: 'economy',
            booking: booking,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final realtime = AppScope.instance.rideRealtime as MockRideRealtime;
      realtime.holdAssignment();
      realtime.emit(
        RideStatus.driverArriving,
        latitude: _pickup.latitude,
        longitude: _pickup.longitude,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return realtime;
    }

    // Owner 2026-12-25: the price stands in the trip card's payment line.
    double cardPrice(WidgetTester tester) {
      final line = tester.widget<HereTripCard>(find.byType(HereTripCard));
      final amount = RegExp(r'(\d+),(\d\d)').allMatches(line.payment).single;
      return double.parse('${amount[1]}.${amount[2]}');
    }

    Future<void> run(WidgetTester tester, [int count = 30]) async {
      for (var i = 0; i < count; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> noShowThenSearchAgain(
      WidgetTester tester,
      MockRideRealtime realtime,
    ) async {
      realtime.emit(
        RideStatus.driverWaiting,
        latitude: _pickup.latitude,
        longitude: _pickup.longitude,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      realtime.emit(RideStatus.noShow);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(find.text(L10n.current.searchAgain), findsOneWidget);
      await tester.tap(find.text(L10n.current.searchAgain));
    }

    testWidgets('with the trip\'s discount: the ride card shows fare - '
        'discount before boarding', (tester) async {
      await waiting(tester, discountMinor: promoOff);
      expect(cardPrice(tester), (promoFull - promoOff) / 100);
      expect(find.textContaining(kr(promoFull - promoOff)), findsWidgets);
      expect(find.textContaining(kr(promoFull)), findsNothing);
      await shot(tester, 'promo-waiting-discount');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('without a discount: the fare, as before', (tester) async {
      await waiting(tester, discountMinor: 0);
      expect(cardPrice(tester), promoFull / 100);
      expect(find.textContaining(kr(promoFull)), findsWidgets);
      expect(find.textContaining(kr(promoFull - promoOff)), findsNothing);
      await shot(tester, 'promo-waiting-plain');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('on board the screen keeps the trip\'s fare (the pay-in-car '
        'amount there is Movera credit batch 1\'s line, never taken off '
        'twice)', (tester) async {
      final realtime = await waiting(tester, discountMinor: promoOff);
      expect(cardPrice(tester), (promoFull - promoOff) / 100);
      realtime.emit(
        RideStatus.driverWaiting,
        latitude: _pickup.latitude,
        longitude: _pickup.longitude,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      realtime.emit(RideStatus.tripStarted);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      final card = find.byType(HereTripCard);
      if (card.evaluate().isNotEmpty) {
        expect(cardPrice(tester), promoFull / 100);
      }
      expect(find.textContaining(kr(promoFull - promoOff)), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again after a no-show, the discount is gone: a '
        'rise, the rider is asked 250 kr first', (tester) async {
      final booking = _Booking([_quote('q_plain', promotion: false)]);
      final realtime = await waiting(
        tester,
        discountMinor: promoOff,
        booking: booking,
      );
      await noShowThenSearchAgain(tester, realtime);
      await run(tester, 10);
      _expectAsked(promoFull);
      expect(booking.quoteIds, isEmpty);
      expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
      await tester.tap(_accept);
      await run(tester, 10);
      expect(booking.quoteIds, ['q_plain']);
      expect(booking.totals, [promoFull]);
      expect(booking.accepted, [true]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again with a card after a no-show, the discount is '
        'gone: asked 250 kr and the card is not blamed', (tester) async {
      final booking = _Booking([_quote('q_plain', promotion: false)]);
      final realtime = await waiting(
        tester,
        discountMinor: promoOff,
        booking: booking,
        brand: _card,
      );
      await noShowThenSearchAgain(tester, realtime);
      await run(tester, 10);
      expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
      _expectAsked(promoFull);
      expect(booking.quoteIds, isEmpty);
      await tester.tap(_accept);
      await run(tester, 10);
      expect(booking.quoteIds, ['q_plain']);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, the same discount: no question', (tester) async {
      final booking = _Booking([_quote('q_promo', promotion: true)]);
      final realtime = await waiting(
        tester,
        discountMinor: promoOff,
        booking: booking,
      );
      await noShowThenSearchAgain(tester, realtime);
      await run(tester, 10);
      expect(find.byType(PriceUpdatedDialog), findsNothing);
      expect(booking.quoteIds, ['q_promo']);
      expect(booking.prices, [promoFull / 100]);
      expect(booking.accepted, [false]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('search again, 409 discount_not_available: nothing booked, '
        'the rider is told, priced again, the new price asked; a yes books '
        'the new quote', (tester) async {
      final booking = _Booking([
        _quote('q_promo', promotion: true),
        _quote('q_plain', promotion: false),
      ], refuseFirst: true);
      final realtime = await waiting(
        tester,
        discountMinor: promoOff,
        booking: booking,
      );
      await noShowThenSearchAgain(tester, realtime);
      await run(tester, 10);
      expect(booking.quoteIds, ['q_promo']);
      expect(booking.quotesAsked, 2);
      expect(find.text(L10n.current.promotionOfferEnded), findsOneWidget);
      _expectAsked(promoFull);
      await shot(tester, 'promo-waiting-offer-ended');
      await tester.tap(_accept);
      await run(tester, 10);
      expect(booking.quoteIds, ['q_promo', 'q_plain']);
      expect(booking.accepted, [false, true]);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
