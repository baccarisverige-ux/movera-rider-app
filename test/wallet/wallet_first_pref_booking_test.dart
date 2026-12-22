import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/application/scheduled_ride_booking.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../reservations/scheduled_quote_harness.dart';

/// L-WALLET-FIRST-SWITCH (owner decision 2026-12-19, "Make it work"): the
/// Wallet tab switch "use Movera balance first" (`movera_wallet_first`) is
/// the start value of every new ride; a missing pref is ON. Switched OFF,
/// booking does not use credit. The Payment sheet's switch stays "this ride
/// only" and never writes the pref. While the rider owes, it is locked ON.
class _Quotes implements QuoteRepository {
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
  }) async => RideQuote(
    id: 'quote-$rideType',
    rideType: rideType,
    totalMinor: 25900,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'signature',
  );
}

/// Records what Confirm sends; books nothing (throws after recording).
class _RecordingBooking extends BookingController {
  final walletFirst = <bool>[];
  final walletMinor = <int>[];
  final methods = <String>[];

  /// W3's ready check: the phone wallet (Apple / Google Pay) is not set up.
  @override
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async => false;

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
    walletFirst.add(useWalletFirst);
    walletMinor.add(walletAmountMinor);
    methods.add(paymentMethod);
    throw StateError('stop here');
  }
}

/// Keeps the draft a Book-later confirm creates.
class _DraftReservations extends ReservationController {
  _DraftReservations()
    : super(
        store: LocalReservationRepository(storage: MemoryReservationStorage()),
      );

  ReservationDraft? draft;

  @override
  Future<Reservation> create(ReservationDraft draft) {
    this.draft = draft;
    return super.create(draft);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const prefKey = WalletStore.walletFirstKey;
  const balanceKey = 'movera_wallet_balance';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..restoreFromBackend(RideStatus.idle);
    await RideSnapshotStore.clear();
  });

  RideSelectionController selection({
    BookingMode? mode,
    DefaultPaymentStore? paymentStore,
  }) => RideSelectionController(
    catalog: RideCatalogController(
      api: ApiClient(
        client: MockClient(
          (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
        ),
      ),
      cache: MemoryRideCatalogCache(),
    ),
    quotes: _Quotes(),
    flags: const FeatureFlags(),
    bookingMode: mode ?? BookingMode.now,
    paymentStore: paymentStore,
  );

  /// Pumps Select Ride; [settle] pumps of 100 ms after it (0 = none).
  Future<void> open(
    WidgetTester tester,
    RideSelectionController s, {
    BookingController? booking,
    int settle = 20,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(s.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Arlanda Airport',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.6519, 17.9186),
          selection: s,
          booking: booking,
        ),
      ),
    );
    for (var i = 0; i < settle; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.text('Select Movera'));
    for (var i = 0; i < 28; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SetPickupPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  /// The wire of a booking with [walletFirst] / [walletMinor] as Confirm
  /// handed them over: the contract POST /trips body and the legacy
  /// POST /rides body (the wallet hold the server applies).
  Future<({Map<String, dynamic> trips, Map<String, dynamic> hold})> wire({
    required bool walletFirst,
    required int walletMinor,
  }) async {
    Map<String, dynamic>? trips;
    Map<String, dynamic>? hold;
    final soon = DateTime.now().toUtc().add(const Duration(minutes: 5));
    Map<String, dynamic> trip() => {
      'tripId': 'trp_1',
      'rideId': 'trp_1',
      'status': 'searching',
      'version': 3,
      'sequence': 2,
      'kind': 'live',
      'createdAt': '2026-12-19T10:00:00.000Z',
      'updatedAt': '2026-12-19T10:00:00.000Z',
      'riderId': 'rdr_1',
      'zoneId': 'Z001',
      'categoryId': 'economy',
      'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'A'},
      'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': 'B'},
      'stops': <Object>[],
      'fare': {'amountMinor': 25900, 'currency': 'SEK'},
      'fareLines': <Object>[],
      'paymentMethod': 'cash',
      'ratingStatus': 'not_requested',
      'pinRequired': false,
      'quote': {
        'quoteId': 'qte_1',
        'total': {'amountMinor': 25900, 'currency': 'SEK'},
        'expiresAt': soon.toIso8601String(),
      },
    };
    http.Response answer(http.Request request) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.path == '/api/v1/trips') trips = body;
      if (request.url.path == '/api/v1/rides') hold = body;
      return http.Response(
        jsonEncode(trip()),
        201,
        headers: {'content-type': 'application/json'},
      );
    }

    Future<void> book(ApiClient api) async {
      try {
        await BookingCoordinator(api: api).submitFinding(
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupLat: 59.3326,
          pickupLng: 18.0649,
          destinationLat: 59.3143,
          destinationLng: 18.0735,
          rideType: 'economy',
          price: 259,
          paymentMethod: 'cash',
          quoteId: 'qte_1',
          quoteSignedPayload: 'signature',
          quoteExpiresAt: soon,
          quoteTotalMinor: 25900,
          quoteCurrency: 'SEK',
          useWalletFirst: walletFirst,
          walletAmountMinor: walletMinor,
        );
      } catch (_) {
        // Only the request body is checked here.
      }
      FindingDriverController.active = null;
      AppScope.instance.ride
        ..rideId = null
        ..restoreFromBackend(RideStatus.idle);
      await RideSnapshotStore.clear();
    }

    await book(
      ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.movera.test',
        ),
        client: MockClient((r) async => answer(r)),
      ),
    );
    await book(ApiClient(client: MockClient((r) async => answer(r))));
    return (trips: trips!, hold: hold!);
  }

  testWidgets('1: pref OFF + a positive balance: the ride starts OFF, no '
      'wallet part, POST /trips walletFirst false, hold useWalletFirst '
      'false (fail-before: every ride started ON)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      balanceKey: 50.0,
      prefKey: false,
    });
    final s = selection();
    final booking = _RecordingBooking();
    await open(tester, s, booking: booking);
    expect(s.walletBalance, 50);
    expect(s.useWalletFirst, isFalse);
    expect(s.walletAppliedKr(259), 0);
    expect(find.text('Your wallet is used first'), findsNothing);

    await confirm(tester);
    expect(booking.walletFirst, [false]);
    expect(booking.walletMinor, [0]);
    await close(tester);

    final sent = await tester.runAsync(
      () => wire(
        walletFirst: booking.walletFirst.single,
        walletMinor: booking.walletMinor.single,
      ),
    );
    expect(sent!.trips['walletFirst'], isFalse);
    expect(sent.hold['useWalletFirst'], isFalse);
    expect(sent.hold['walletAmountMinor'], 0);
  });

  testWidgets('2: pref OFF: a booked (Book for later) ride sends '
      'walletFirst false (fail-before: true)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      balanceKey: 50.0,
      prefKey: false,
    });
    final s = selection(mode: BookingMode.scheduled);
    await open(tester, s);
    expect(s.useWalletFirst, isFalse);

    final wall = PickupSchedule.stockholm
        .minimumPickup(DateTime.now())
        .add(const Duration(hours: 2));
    final ride = s.rideById('economy');
    s.selectRide(ride.id, ride.price);
    s.scheduleFor(wall);
    adoptScheduledQuote(s, 'economy');
    final reservations = _DraftReservations();
    await tester.runAsync(
      () => ScheduledRideBooking.confirm(
        reservations: reservations,
        selection: s,
        pickup: const ReservationPlace(
          label: 'Klockarvägen 37',
          lat: 59.3293,
          lng: 18.0686,
        ),
        destination: const ReservationPlace(
          label: 'Arlanda Airport',
          lat: 59.6519,
          lng: 17.9186,
        ),
      ),
    );
    expect(reservations.draft, isNotNull);
    expect(reservations.draft!.walletFirst, isFalse);
    await close(tester);
  });

  testWidgets('3: race: pref OFF and Confirm at once after open still sends '
      'false (fail-before: true until the async load ended)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      balanceKey: 50.0,
      prefKey: false,
    });
    final s = selection();
    final booking = _RecordingBooking();
    await open(tester, s, booking: booking, settle: 0);
    // Nothing has been awaited yet: the pref is not read.
    expect(s.useWalletFirst, isFalse);
    await confirm(tester);
    expect(booking.walletFirst, [false]);
    expect(booking.walletMinor, [0]);
    await close(tester);
  });

  for (final saved in <bool?>[true, null]) {
    testWidgets('4: pref ${saved == null ? 'missing' : 'ON'}: the ride '
        'starts ON and uses the wallet', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        balanceKey: 50.0,
        prefKey: ?saved,
      });
      final s = selection();
      final booking = _RecordingBooking();
      await open(tester, s, booking: booking);
      expect(s.useWalletFirst, isTrue);
      expect(s.walletAppliedKr(259), 50);
      await confirm(tester);
      expect(booking.walletFirst, [true]);
      expect(booking.walletMinor, [5000]);
      await close(tester);
    });
  }

  testWidgets('5: pref OFF but the rider owes: locked ON, sends true', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      balanceKey: -20.0,
      prefKey: false,
    });
    final s = selection();
    final booking = _RecordingBooking();
    await open(tester, s, booking: booking);
    expect(s.walletFirstLocked, isTrue);
    expect(s.useWalletFirst, isTrue);
    s.useWalletFirst = false;
    expect(s.useWalletFirst, isTrue);
    await confirm(tester);
    expect(booking.walletFirst, [true]);
    await close(tester);
  });

  testWidgets('6: the Payment sheet switch is for this ride only: the pref '
      'is not written and the next ride starts from the pref', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      balanceKey: 50.0,
      prefKey: false,
    });
    final first = selection();
    await open(tester, first);
    expect(first.useWalletFirst, isFalse);

    await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(PaymentScreenPage), findsOneWidget);
    await tester.tap(find.text('Movera credit: 50,00\u00A0kr'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('movera-balance-switch')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // This ride now uses the wallet ...
    expect(first.useWalletFirst, isTrue);
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(first.useWalletFirst, isTrue);
    // ... but the saved pref is still OFF.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(prefKey), isFalse);
    await close(tester);

    final next = selection();
    await open(tester, next);
    expect(next.useWalletFirst, isFalse);
    await close(tester);
  });

  for (final owes in [false, true]) {
    testWidgets('7: the pref cannot be read: the ride starts OFF and sends '
        'false${owes ? '; while the rider owes it is still locked ON' : ''} '
        '(fail-before: fell back to ON)', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        balanceKey: owes ? -20.0 : 50.0,
        // Not a bool: reading the pref throws.
        prefKey: 'unreadable',
      });
      final s = selection();
      final booking = _RecordingBooking();
      await open(tester, s, booking: booking);
      expect(s.walletFirstLocked, owes);
      expect(s.useWalletFirst, owes);
      if (!owes) expect(s.walletAppliedKr(259), 0);
      await confirm(tester);
      expect(booking.walletFirst, [owes]);
      if (!owes) expect(booking.walletMinor, [0]);
      await close(tester);
    });
  }

  for (final saved in [true, false]) {
    testWidgets('8: W hides the Apple Pay row (phone wallet not ready): the '
        'pref ${saved ? 'ON' : 'OFF'} never picks it; the ride falls back to '
        'Pay in car and the pref only sets the wallet part', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        SharedPreferences.setMockInitialValues(<String, Object>{
          balanceKey: 50.0,
          prefKey: saved,
          // The rider's remembered default is Apple Pay.
          PrefsDefaultPaymentStore.key: 'apple',
        });
        final s = selection(paymentStore: const PrefsDefaultPaymentStore());
        final booking = _RecordingBooking();
        await open(tester, s, booking: booking);
        // The zone lists Apple Pay, but W's ready check said no.
        s.setZonePaymentMethods(const ['cash', 'apple_pay']);
        await tester.pump();
        expect(s.platformPayReady, isFalse);
        List<String> brands() => [for (final p in s.payments()) p.brand];
        expect(brands(), isNot(contains('apple')));
        expect(brands(), isNot(contains('google_pay')));
        expect(s.selectedPaymentItem()?.brand, 'cash');
        expect(s.useWalletFirst, saved);
        expect(s.walletAppliedKr(259), saved ? 50 : 0);

        await confirm(tester);
        expect(booking.methods, ['cash']);
        expect(booking.walletFirst, [saved]);
        expect(booking.walletMinor, [saved ? 5000 : 0]);
        // Control: the row is hidden only by W's ready check; once ready
        // it is offered, and the pref still did not choose it.
        s.setPlatformPayReady(true);
        expect(brands(), contains('apple'));
        expect(s.useWalletFirst, saved);
        await close(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
