// DEEP-RIDER-REOPEN-BOOKED-PRICE and its neighbours: the ride page shows the
// price, the car class and the pay-in-car line of the newest trip, live and
// after the app was closed and opened again. Before boarding paid waiting is
// not in the price shown: it has its own counter (owner Q5, v0.18.7).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/open_cancel_via_menu.dart';
import 'trip_price_world.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    L10n.use('en');
  });
  tearDown(() => AppScope.instance.ride.reset());

  const arriving = RideStatus.driverArriving;
  const waiting = RideStatus.driverWaiting;
  const onBoard = RideStatus.tripInProgress;

  /// What the page says: [now] is there and none of [not] is.
  void says(RidePage page, int now, [List<int> not = const []]) {
    final amounts = page.amounts();
    expect(amounts, contains(now));
    for (final old in not) {
      expect(amounts, isNot(contains(old)));
    }
  }

  testWidgets('before boarding a changed fare is shown at once, and after a '
      'reopen; an older trip last changes nothing', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('a'));
    says(page, 259);
    await page.event(
      serverTrip('a', version: 6, fare: 21900, status: 'driver_to_pickup'),
      arriving,
    );
    says(page, 219, [259]);
    await page.event(
      serverTrip('a', version: 5, status: 'driver_to_pickup'),
      arriving,
    );
    says(page, 219, [259]);
    expect((await page.reopen()).price, 219);
    says(page, 219, [259]);
    await page.close();
  });

  testWidgets('6 waiting corrected by staff at the pickup: the price stays, '
      'live and after a reopen; boarding shows the fare', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('b'));
    Map<String, Object?> corrected(int version, String status) => serverTrip(
      'b',
      version: version,
      fare: 28900,
      waiting: 3000,
      status: status,
    );
    await page.event(
      corrected(6, 'arrived'),
      waiting,
      extra: {waitingChargedSoFarKey: sek(3000)},
    );
    says(page, 259, [289]);
    expect((await page.reopen()).price, 259);
    await page.event(
      corrected(6, 'arrived'),
      waiting,
      extra: {waitingChargedSoFarKey: sek(3000)},
    );
    says(page, 259, [289]);
    await page.event(corrected(7, 'in_trip'), onBoard);
    says(page, 289, [259]);
    await page.close();
  });

  testWidgets('6 a changed fare first, then the waiting correction: the page '
      'holds the changed price', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('c'));
    await page.event(
      serverTrip('c', version: 6, fare: 31900, status: 'driver_to_pickup'),
      arriving,
    );
    await page.event(
      serverTrip(
        'c',
        version: 7,
        fare: 34900,
        waiting: 3000,
        status: 'arrived',
      ),
      waiting,
    );
    says(page, 319, [259, 349]);
    expect((await page.reopen()).price, 319);
    says(page, 319, [259, 349]);
    await page.close();
  });

  for (final version in [8, 9]) {
    testWidgets('4 waiting charged, boarding, a reopen; the server says '
        'version $version (saved 8): the fare with the waiting', (
      tester,
    ) async {
      final page = RidePage(tester);
      await page.open(
        onTheWay('d', version: 8, status: RideStatus.tripInProgress),
      );
      await page.event(
        serverTrip(
          'd',
          version: version,
          fare: 28900,
          waiting: 3000,
          status: 'in_trip',
        ),
        onBoard,
      );
      says(page, 289, [259]);
      expect((await page.reopen()).price, 289);
      says(page, 289, [259]);
      await page.close();
    });
  }

  testWidgets('3 a route change on board, then a reopen: the new fare', (
    tester,
  ) async {
    final page = RidePage(tester);
    await page.open(onTheWay('e', version: 8, status: onBoard));
    await page.event(
      serverTrip('e', version: 9, fare: 31900, status: 'in_trip'),
      onBoard,
    );
    expect((await page.reopen()).price, 319);
    says(page, 319, [259]);
    // The server repeats the version this phone saved.
    await page.event(
      serverTrip('e', version: 9, fare: 31900, status: 'in_trip'),
      onBoard,
    );
    says(page, 319, [259]);
    await page.close();
  });

  testWidgets('5 another driver after an upgrade: the same price and class', (
    tester,
  ) async {
    final page = RidePage(tester);
    await page.open(
      onTheWay(
        'f',
        price: 339,
      ).copyWith(categoryId: 'priority', rideType: 'Priority'),
    );
    await page.event(
      serverTrip(
        'f',
        version: 7,
        fare: 33900,
        category: 'priority',
        status: 'accepted',
      ),
      RideStatus.driverAssigned,
      driver: bo,
    );
    says(page, 339, [259]);
    final saved = await page.reopen();
    expect(saved.price, 339);
    expect(saved.rideType, 'Priority');
    await page.close();
  });

  testWidgets('1 the class and price the phone missed (closed while the '
      'upgrade was made) come with the next trip', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('g'));
    await page.event(
      serverTrip(
        'g',
        version: 6,
        fare: 33900,
        category: 'priority',
        status: 'driver_to_pickup',
      ),
      arriving,
    );
    says(page, 339, [259]);
    final saved = (await RideSnapshotStore.read())!;
    expect(saved.categoryId, 'priority');
    expect(saved.rideType, 'Priority');
    // "Search again" asks for the class the ride has.
    expect(AppScope.instance.ride.bookedCategoryId, 'priority');
    await page.close();
  });

  testWidgets('7 a promotion applied and dropped before boarding, the saved '
      'ride too', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('h'));
    await page.event(
      serverTrip('h', version: 6, off: 5000, status: 'driver_to_pickup'),
      arriving,
    );
    says(page, 209, [259]);
    expect((await page.reopen()).payPrice, 209);
    says(page, 209, [259]);
    await page.event(
      serverTrip('h', version: 7, status: 'driver_to_pickup'),
      arriving,
    );
    says(page, 259, [209]);
    expect((await page.reopen()).payPrice, 259);
    await page.close();
  });

  for (final version in [8, 9]) {
    testWidgets('7 Movera credit on board after a reopen, version $version '
        '(saved 8), with the saved ride on', (tester) async {
      final page = RidePage(tester);
      await page.open(onTheWay('i', version: 8, status: onBoard));
      await page.event(
        serverTrip(
          'i',
          version: version,
          credit: 5000,
          cash: 20900,
          status: 'in_trip',
        ),
        onBoard,
      );
      says(page, 209);
      // The weekly cap took it back: no credit, nothing less to pay.
      await page.event(
        serverTrip('i', version: 10, status: 'in_trip'),
        onBoard,
      );
      says(page, 259, [209]);
      await page.close();
    });
  }

  testWidgets('8 the payment changed to the card with a promotion: the '
      'price on board is what the card pays', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('j', version: 8, status: onBoard));
    await page.event(
      serverTrip('j', version: 8, off: 5000, card: 20900, status: 'in_trip'),
      onBoard,
    );
    says(page, 209, [259]);
    await page.reopen();
    says(page, 209, [259]);
    await page.close();
  });

  testWidgets('8 and 10 the wallet part of the trip is saved with it', (
    tester,
  ) async {
    final page = RidePage(tester);
    await page.open(onTheWay('k'));
    await page.event(
      serverTrip('k', version: 6, wallet: 4000, status: 'driver_to_pickup'),
      arriving,
    );
    expect((await RideSnapshotStore.read())!.walletAmountMinor, 4000);
    await page.event(
      serverTrip('k', version: 7, status: 'driver_to_pickup'),
      arriving,
    );
    expect((await RideSnapshotStore.read())!.walletAmountMinor, 0);
    await page.close();
  });

  testWidgets('10 the end-early words name the fare of the trip after a '
      'reopen', (tester) async {
    final page = RidePage(tester);
    await page.open(onTheWay('l', version: 8, status: onBoard));
    await page.event(
      serverTrip(
        'l',
        version: 8,
        fare: 28900,
        waiting: 3000,
        status: 'in_trip',
      ),
      onBoard,
    );
    await openCancelViaMenu(tester);
    await page.pump();
    final words = page.texts().where((t) => t.startsWith('Booked price for'));
    expect(words, hasLength(1));
    expect(words.single, contains('289'));
    await page.close();
  });

  testWidgets('10 the cancel fee counts from the fare of the trip', (
    tester,
  ) async {
    final page = RidePage(tester);
    await page.open(onTheWay('m'));
    await page.event(
      serverTrip('m', version: 6, fare: 40000, status: 'driver_to_pickup'),
      arriving,
      extra: {
        acceptedAtKey: DateTime.now()
            .subtract(const Duration(minutes: 30))
            .toUtc()
            .toIso8601String(),
        termsKey: {
          'currency': 'SEK',
          'freeWaitMin': 2,
          'waitPerMin': sek(500),
          'noShowFee': sek(0),
          'noShowAfterMin': 5,
          'cancelRule': {'type': 'percent', 'value': 50, 'freeMin': 2},
        },
      },
    );
    await openCancelViaMenu(tester);
    await page.pump();
    expect(
      page.texts().where((t) => t.contains('Cancelling now costs')).single,
      contains('200'),
    );
    await page.close();
  });

  testWidgets('9 a booked ride whose price changed while its live page is '
      'open', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv',
      ),
    );
    await controller.create(
      ReservationDraft(
        scheduledPickupAt: DateTime.now().add(const Duration(hours: 3)),
        pickup: const ReservationPlace(
          label: 'Stockholm Central',
          lat: 59.33,
          lng: 18.059,
        ),
        destination: const ReservationPlace(
          label: 'Arlanda Airport',
          lat: 59.6519,
          lng: 17.9186,
        ),
        categoryId: 'economy',
        categoryName: 'Movera',
        categoryImage: 'assets/images/rides/movera.webp',
        price: 349,
        paymentMethod: 'Pay in car',
      ),
    );
    await controller.assignMockDriver(
      'rsv',
      driver: const ReservationDriver(
        firstName: 'Amina',
        rating: 4.9,
        vehicle: 'Volvo EX40',
        plate: 'ABC 123',
      ),
    );
    final live = await controller.update(
      'rsv',
      const ReservationPatch(status: ReservationStatus.driverEnRoute),
    );
    final page = RidePage(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ReservationLiveRide.pageFor(live, controller: controller),
      ),
    );
    await page.pump();
    says(page, 349);
    await controller.update('rsv', const ReservationPatch(price: 399));
    await page.pump();
    expect(find.byType(WaitingForDriver), findsOneWidget);
    says(page, 399, [349]);
    await page.close();
  });
}
