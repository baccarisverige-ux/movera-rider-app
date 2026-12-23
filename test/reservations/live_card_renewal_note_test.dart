// Row L-LIVE-CARD-RENEWAL-NOTE (session G, question 46): a booked card
// ride that goes live while its new hold is refused, or after the server
// moved it to pay in the car, must say so on the live ride page too, with
// the same note as the booked ride page (contract 0.18.252
// renewalRefused.texts).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

const _driver = ReservationDriver(
  firstName: 'Amina',
  rating: 4.9,
  vehicle: 'Volvo EX40',
  plate: 'ABC 123',
);

Future<ReservationController> _live(
  WidgetTester t,
  CardRenewal? renewal, {
  CardRenewalConfirm? confirm,
  bool? zoneCash,
  Future<void> Function(BuildContext, RidePaymentMethod)? change,
}) async {
  final now = DateTime.now();
  final storage = MemoryReservationStorage();
  final first = ReservationController(
    store: LocalReservationRepository(
      storage: storage,
      nextId: () => 'rsv-live-card',
    ),
    clock: () => now,
  );
  addTearDown(first.dispose);
  final created = await first.create(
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
  await first.assignMockDriver(created.reservationId, driver: _driver);
  await first.update(
    created.reservationId,
    const ReservationPatch(status: ReservationStatus.driverEnRoute),
  );
  // The server's cardRenewal is on the stored ride (as a list read keeps it).
  final stored = jsonDecode(storage.value!);
  for (final ride in (stored is Map ? stored.values : stored) as Iterable) {
    for (final r in ride is List ? ride : [ride]) {
      if (r is Map && renewal != null) r['cardRenewal'] = renewal.toJson();
    }
  }
  final controller = ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(jsonEncode(stored)),
      nextId: () => 'rsv-live-card',
    ),
    clock: () => now,
  );
  addTearDown(controller.dispose);
  await t.runAsync(() => controller.hydrate(always: true));
  final live = controller.byId(created.reservationId)!;
  expect(live.cardRenewal?.state, renewal?.state);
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
        live,
        controller: controller,
        cardConfirm: confirm,
        payInCarOffered: () async => zoneCash,
        changeRidePayment: change,
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  expect(find.byType(WaitingForDriver), findsOneWidget);
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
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

  testWidgets('a Confirm card that worked clears the note (L 09:17)', (
    t,
  ) async {
    final api = ApiClient(
      env: AppEnv.current,
      client: MockClient((request) async {
        final body = request.method == 'GET'
            ? {
                'tripId': 'rsv-live-card',
                'version': 5,
                'paymentMethod': 'card',
                'paymentMethodId': 'pm_visa',
                'cardRenewal': {'state': 'confirm_needed'},
              }
            : {
                'tripId': 'rsv-live-card',
                'version': 6,
                'paymentMethod': 'card',
                'paymentMethodId': 'pm_visa',
              };
        return http.Response(jsonEncode(body), 200);
      }),
    );
    await _live(
      t,
      CardRenewal(
        state: CardRenewal.confirmNeeded,
        payInCarAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      ),
      confirm: CardRenewalConfirm(api: api, session: RideSession()),
    );
    final button = find.byKey(const ValueKey('card-renewal-confirm'));
    await t.ensureVisible(button);
    await t.tap(button);
    for (var i = 0; i < 5; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    expect(find.byKey(const ValueKey('card-renewal-note')), findsNothing);
  });

  testWidgets('the ride read again without cardRenewal: the note goes', (
    t,
  ) async {
    var withRenewal = true;
    final pickup = DateTime.now().toUtc().add(const Duration(minutes: 30));
    Map<String, Object?> trip() => {
      'tripId': 'trp_1',
      'kind': 'scheduled',
      'status': 'accepted',
      'version': 3,
      'categoryId': 'economy',
      'scheduledAt': pickup.toIso8601String(),
      'createdAt': '2026-12-20T05:00:00Z',
      'pickup': {'address': 'Home', 'lat': 59.33, 'lng': 18.06},
      'dropoff': {'address': 'Arlanda', 'lat': 59.65, 'lng': 17.93},
      'stops': <Object>[],
      'fare': {'amountMinor': 45000, 'currency': 'SEK'},
      'paymentMethod': 'cash',
      'driver': {'driverId': 'drv_1', 'firstName': 'Amina'},
      if (withRenewal) 'cardRenewal': {'state': 'moved_to_pay_in_car'},
    };
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
      client: MockClient(
        (request) async => http.Response(
          jsonEncode(
            request.url.path == '/api/v1/rider/trips'
                ? {
                    'items': [trip()],
                    'nextCursor': null,
                  }
                : trip(),
          ),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final controller = ReservationController(
      store: ApiReservationRepository(api: api),
      environment: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
    );
    addTearDown(controller.dispose);
    await t.runAsync(() => controller.hydrate(always: true));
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
          controller.byId('trp_1')!,
          controller: controller,
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
    // The server's ride no longer has cardRenewal (a new hold covers it).
    withRenewal = false;
    await t.runAsync(() => controller.hydrate(always: true));
    expect(controller.byId('trp_1')?.cardRenewal, isNull);
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('card-renewal-note')), findsNothing);
  });

  testWidgets('no pay in the car in the zone: the live note keeps the time', (
    t,
  ) async {
    await _live(
      t,
      CardRenewal(
        state: CardRenewal.refused,
        payInCarAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      ),
      zoneCash: false,
    );
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump();
    expect(find.textContaining('Choose another card by'), findsOneWidget);
    expect(find.textContaining('Otherwise you pay in the car'), findsNothing);
  });

  for (final (name, picked, gone) in [
    ('another method: the note goes', 'cash', true),
    ('the same method again: the note stays', null, false),
  ]) {
    testWidgets('Change payment method, $name (L 09:50)', (t) async {
      await _live(
        t,
        CardRenewal(
          state: CardRenewal.refused,
          payInCarAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        ),
        // The switch's answer: the server's method after the change.
        change: (_, method) async {
          if (picked != null) method.value = picked;
        },
      );
      final button = find.byKey(const ValueKey('card-renewal-change'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const ValueKey('card-renewal-note')),
        gone ? findsNothing : findsOneWidget,
      );
    });
  }
}
