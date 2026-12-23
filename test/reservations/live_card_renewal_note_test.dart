// Row L-LIVE-CARD-RENEWAL-NOTE (session G, question 46): a booked card
// ride that goes live while its new hold is refused, or after the server
// moved it to pay in the car, must say so on the live ride page too, with
// the same note as the booked ride page (contract 0.18.252
// renewalRefused.texts).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _driver = ReservationDriver(
  firstName: 'Amina',
  rating: 4.9,
  vehicle: 'Volvo EX40',
  plate: 'ABC 123',
);

Future<void> _live(WidgetTester t, CardRenewal? renewal) async {
  final now = DateTime.now();
  final controller = ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(),
      nextId: () => 'rsv-live-card',
    ),
    clock: () => now,
  );
  addTearDown(controller.dispose);
  final created = await controller.create(
    ReservationDraft(
      scheduledPickupAt: now.add(const Duration(minutes: 30)),
      pickup: const ReservationPlace(label: 'Home', lat: 59.33, lng: 18.06),
      destination: const ReservationPlace(
        label: 'Arlanda',
        lat: 59.65,
        lng: 17.93,
      ),
      categoryId: 'comfort',
      categoryName: 'Comfort',
      categoryImage: 'assets/images/rides/comfort.webp',
      price: 450,
      paymentMethod: 'Visa •••• 4242',
      paymentBrand: 'card:pm_visa',
    ),
  );
  await controller.assignMockDriver(created.reservationId, driver: _driver);
  final live = await controller.update(
    created.reservationId,
    const ReservationPatch(status: ReservationStatus.driverEnRoute),
  );
  final key = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    MaterialApp(
      navigatorKey: key,
      home: const Scaffold(body: Text('root')),
    ),
  );
  key.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => ReservationLiveRide.pageFor(
        renewal == null ? live : live.copyWith(cardRenewal: renewal),
        controller: controller,
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  expect(find.byType(WaitingForDriver), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.closed, id: 'bn-earlier');
  });

  testWidgets('moved to pay in the car: the live page says it', (t) async {
    await _live(t, const CardRenewal(state: CardRenewal.movedToPayInCar));
    expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
    expect(find.text(L10n.current.cardRenewalPayInCarTitle), findsOneWidget);
    expect(find.text(L10n.current.cardRenewalPayInCarBody), findsOneWidget);
  });

  testWidgets('refused: the live page says it', (t) async {
    await _live(
      t,
      CardRenewal(
        state: CardRenewal.refused,
        payInCarAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      ),
    );
    expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
    expect(find.text(L10n.current.cardRenewalRefusedTitle), findsOneWidget);
    // The zone is not known here: the whole body (L 09:12).
    expect(find.textContaining('Choose another card by'), findsOneWidget);
    expect(find.textContaining('Otherwise you pay in the car'), findsOneWidget);
  });

  testWidgets('no cardRenewal: nothing is said on the live page', (t) async {
    await _live(t, null);
    expect(find.byKey(const ValueKey('card-renewal-note')), findsNothing);
  });
}
