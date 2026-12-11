// PROMOTIONS price (contract 0.18.213): a booked ride (Book for later) with
// a promotion. The quote of a scheduled ride carries `appliedDiscount`
// (judged at the pickup time) and the discount is held at booking, so the
// reservation's trip carries the Movera-paid discount fare line. The booked
// ride screens (Upcoming ride, Review changes, the live booked ride) show
// what the rider pays, fare - discount, before boarding; the fare itself
// stays full (cancel fees count from it). The booking never goes through
// at a discount the rider was not shown. No discount = as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/reservations/presentation/review_changes.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';
import 'promo_kit.dart';

ReservationDraft _draft({int discountMinor = promoOff, double price = 250}) =>
    ReservationDraft(
      scheduledPickupAt: DateTime.now().toUtc().add(const Duration(days: 1)),
      pickup: const ReservationPlace(
        label: 'Sergels torg 1, Stockholm',
        lat: 59.3326,
        lng: 18.0649,
      ),
      destination: const ReservationPlace(
        label: 'Klockarvägen 37, Södertälje',
        lat: 59.2411,
        lng: 17.6031,
      ),
      categoryId: 'economy',
      categoryName: 'Movera',
      categoryImage: 'assets/images/rides/movera.webp',
      price: price,
      moveraDiscountMinor: discountMinor,
      paymentMethod: 'cash',
    );

ApiReservationRepository _repository(PromoServer server) =>
    ApiReservationRepository(
      api: ApiClient(
        client: server.client,
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.example.test',
        ),
      ),
    );

Widget _page(Widget home) => framed(
  MaterialApp(
    locale: const Locale(testLang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    debugShowCheckedModeBanner: false,
    home: home,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use(testLang);
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });

  group('the booked trip', () {
    test(
      'booked with the discount the rider saw: the trip\'s discount line '
      'is kept, the fare stays full, the rider pays fare - discount',
      () async {
        final server = PromoServer();
        final ride = await _repository(server).createReservation(_draft());
        expect(server.tripBodies, hasLength(1));
        expect(ride.price, promoFull / 100);
        expect(ride.moveraDiscountMinor, promoOff);
        expect(ride.payPrice, (promoFull - promoOff) / 100);
        expect(ReservationFormat.price(ride), kr(promoFull - promoOff));
        // Kept over a save.
        final read = Reservation.tryParse(ride.toJson())!;
        expect(read.moveraDiscountMinor, promoOff);
        expect(read.payPrice, 200);
      },
    );

    test(
      'from boarding on and in History the price is as before (the '
      'pay-in-car line and the receipt are Movera credit batch 1\'s)',
      () async {
        final ride = await _repository(
          PromoServer(),
        ).createReservation(_draft());
        for (final status in [
          ReservationStatus.scheduled,
          ReservationStatus.driverAssignmentPending,
          ReservationStatus.driverAssigned,
          ReservationStatus.driverEnRoute,
          ReservationStatus.driverArrived,
        ]) {
          expect(
            ReservationFormat.price(ride.copyWith(status: status)),
            kr(promoFull - promoOff),
            reason: status.name,
          );
        }
        for (final status in [
          ReservationStatus.inProgress,
          ReservationStatus.completed,
          ReservationStatus.cancelled,
        ]) {
          expect(
            ReservationFormat.price(ride.copyWith(status: status)),
            kr(promoFull),
            reason: status.name,
          );
        }
      },
    );

    test('no promotion: no discount, the price as before', () async {
      final server = PromoServer()..promotion = false;
      final ride = await _repository(
        server,
      ).createReservation(_draft(discountMinor: 0));
      expect(ride.price, promoFull / 100);
      expect(ride.moveraDiscountMinor, 0);
      expect(ride.payPrice, promoFull / 100);
      expect(ReservationFormat.price(ride), kr(promoFull));
      expect(ride.toJson().containsKey('moveraDiscountMinor'), isFalse);
    });

    test('the discount is gone on the quote booked (same total): nothing is '
        'booked, the ride is priced again', () async {
      final server = PromoServer()..promotion = false;
      await expectLater(
        _repository(server).createReservation(_draft()),
        throwsA(isA<ScheduledQuoteRequiredException>()),
      );
      expect(server.tripBodies, isEmpty);
    });

    test('a discount the rider was not shown is not booked silently either: '
        'priced again (it costs less, so it is not asked)', () async {
      final server = PromoServer();
      await expectLater(
        _repository(server).createReservation(_draft(discountMinor: 0)),
        throwsA(isA<ScheduledQuoteRequiredException>()),
      );
      expect(server.tripBodies, isEmpty);
    });

    test('the live booked ride opens with the trip\'s discount (shown '
        'before boarding; on board the fare, as every trip)', () async {
      final store = _repository(PromoServer());
      final controller = ReservationController(store: store);
      addTearDown(controller.dispose);
      final ride = await store.createReservation(_draft());
      final page = ReservationLiveRide.pageFor(ride, controller: controller);
      expect(page.price, promoFull / 100);
      expect(page.moveraDiscountMinor, promoOff);
    });
  });

  group('screens', () {
    Future<(ReservationController, Reservation)> booked(
      PromoServer server, {
      required int discountMinor,
    }) async {
      final controller = ReservationController(store: _repository(server));
      addTearDown(controller.dispose);
      final ride = await controller.create(
        _draft(discountMinor: discountMinor),
      );
      return (controller, ride);
    }

    testWidgets('Upcoming ride with a discount: 200 kr, not 250 kr', (
      tester,
    ) async {
      phone(tester);
      final (controller, ride) = (await tester.runAsync(
        () => booked(PromoServer(), discountMinor: promoOff),
      ))!;
      await tester.pumpWidget(
        _page(
          UpcomingReservationPage(
            reservationId: ride.reservationId,
            controller: controller,
          ),
        ),
      );
      await promoSettle(tester, 10);
      expect(find.textContaining(kr(promoFull - promoOff)), findsWidgets);
      expect(find.textContaining(kr(promoFull)), findsNothing);
      await shot(tester, 'promo-upcoming-ride-discount');
      await promoClose(tester);
    });

    testWidgets('Upcoming ride without a discount: 250 kr, as before', (
      tester,
    ) async {
      phone(tester);
      final (controller, ride) = (await tester.runAsync(
        () => booked(PromoServer()..promotion = false, discountMinor: 0),
      ))!;
      await tester.pumpWidget(
        _page(
          UpcomingReservationPage(
            reservationId: ride.reservationId,
            controller: controller,
          ),
        ),
      );
      await promoSettle(tester, 10);
      expect(find.textContaining(kr(promoFull)), findsWidgets);
      expect(find.textContaining(kr(promoFull - promoOff)), findsNothing);
      await shot(tester, 'promo-upcoming-ride-plain');
      await promoClose(tester);
    });

    testWidgets('Review changes with a discount: the current and the new '
        'price are what the rider pays (200 -> 224), the difference too', (
      tester,
    ) async {
      phone(tester);
      final (controller, ride) = (await tester.runAsync(
        () => booked(PromoServer(), discountMinor: promoOff),
      ))!;
      await tester.pumpWidget(
        _page(
          ReviewChangesPage(
            original: ride,
            // The new route: 280 kr, 56 kr off.
            draft: _draft(price: 280, discountMinor: 5600),
            controller: controller,
          ),
        ),
      );
      await promoSettle(tester, 5);
      expect(find.textContaining(kr(20000)), findsWidgets);
      expect(find.textContaining(kr(22400)), findsWidgets);
      expect(find.textContaining(kr(2400)), findsWidgets);
      expect(find.textContaining(kr(promoFull)), findsNothing);
      expect(find.textContaining(kr(28000)), findsNothing);
      await shot(tester, 'promo-review-changes-discount');
      await promoClose(tester);
    });

    testWidgets('Review changes without a discount: 250 -> 280, as before', (
      tester,
    ) async {
      phone(tester);
      final (controller, ride) = (await tester.runAsync(
        () => booked(PromoServer()..promotion = false, discountMinor: 0),
      ))!;
      await tester.pumpWidget(
        _page(
          ReviewChangesPage(
            original: ride,
            draft: _draft(price: 280, discountMinor: 0),
            controller: controller,
          ),
        ),
      );
      await promoSettle(tester, 5);
      expect(find.textContaining(kr(promoFull)), findsWidgets);
      expect(find.textContaining(kr(28000)), findsWidgets);
      expect(find.textContaining(kr(3000)), findsWidgets);
      expect(find.textContaining(kr(20000)), findsNothing);
      await shot(tester, 'promo-review-changes-plain');
      await promoClose(tester);
    });
  });

  group('Book for later on Choose your ride', () {
    DateTime tomorrow() => StockholmSchedule.clampPickup(
      StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
    );

    Future<void> schedule(WidgetTester tester) async {
      await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
      await promoSettle(tester, 30);
      expect(find.text(L10n.current.confirmAndSchedule), findsOneWidget);
    }

    testWidgets('booked with the promotion: the booked ride keeps the full '
        'fare and its discount, the rider pays 200 kr', (tester) async {
      final server = PromoServer();
      final app = await pumpPromoSelect(
        tester,
        server,
        scheduledFor: tomorrow(),
      );
      await schedule(tester);
      await tester.tap(find.text(L10n.current.confirmAndSchedule));
      await promoSettle(tester, 40);
      expect(find.byType(PriceUpdatedDialog), findsNothing);
      expect(server.tripBodies, hasLength(1));
      final ride = app.reservations.all.single;
      expect(ride.price, promoFull / 100);
      expect(ride.moveraDiscountMinor, promoOff);
      expect(ride.payPrice, (promoFull - promoOff) / 100);
      await promoClose(tester);
    });

    testWidgets('the promotion ended between the price shown and the '
        'booking quote (same total): the rider is asked 250 kr first; a yes '
        'books it without a discount', (tester) async {
      final server = PromoServer();
      final app = await pumpPromoSelect(
        tester,
        server,
        scheduledFor: tomorrow(),
      );
      await schedule(tester);
      server.promotion = false;
      await tester.tap(find.text(L10n.current.confirmAndSchedule));
      await promoSettle(tester, 40);
      final popup = find.byKey(const ValueKey('select-ride-price-updated'));
      expect(popup, findsOneWidget);
      expect(
        find.descendant(
          of: popup,
          matching: find.text(
            L10n.current.bookCategoryForPrice('Movera', kr(promoFull)),
          ),
        ),
        findsOneWidget,
      );
      expect(server.tripBodies, isEmpty);
      await tester.tap(find.byKey(const ValueKey('select-ride-price-accept')));
      await promoSettle(tester, 40);
      expect(server.tripBodies, hasLength(1));
      final ride = app.reservations.all.single;
      expect(ride.price, promoFull / 100);
      expect(ride.moveraDiscountMinor, 0);
      await promoClose(tester);
    });
  });
}
