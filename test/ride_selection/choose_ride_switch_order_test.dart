import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/booking/application/ride_profile_wire.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/ride_selection/application/ride_profile_switcher.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';

/// Owner 2026-12-25, money: after the Business / Personal button on Choose a
/// ride an order carries exactly the profile and the method shown, also when
/// the switch is still on its way.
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

/// Notes what each order carries: the method, and the profile POST /trips
/// reads at that moment.
class _Booking extends BookingController {
  final orders = <(String, String?)>[];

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
    orders.add((paymentMethod, await RideProfileWire.now()));
    throw StateError('stop here');
  }
}

/// The default method is read late.
class _LateStore implements DefaultPaymentStore {
  final answer = Completer<String?>();

  @override
  Future<String?> read() => answer.future;

  @override
  Future<void> save(String brand) async {}
}

const visa = SavedCard(
  id: 'pm_visa',
  brand: 'visa',
  last4: '4242',
  expMonth: 8,
  expYear: 2040,
  holder: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideProfileChoice.forget();
    RideProfileSwitcher.debugMethodOf = (business) async =>
        business ? 'card:pm_visa' : 'cash';
  });
  tearDown(() {
    RideProfileSwitcher.debugMethodOf = null;
    RideProfileChoice.forget();
  });

  Future<RideSelectionController> selection(
    WidgetTester tester, {
    bool card = true,
    DefaultPaymentStore? store,
  }) async {
    final s = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: _Quotes(),
      paymentStore: store,
      flags: const FeatureFlags(),
      savedCards: SavedCardsController(
        store: MemorySavedCardsStore(const [visa]),
      ),
    );
    // Card OFF in production: the zone lists pay in car only.
    s.setZonePaymentMethods(card ? const ['cash', 'card'] : const ['cash']);
    await tester.runAsync(s.loadSavedCards);
    return s;
  }

  Future<_Booking> open(WidgetTester tester) async {
    final s = await selection(tester);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(s.dispose);
    final booking = _Booking();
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
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    s
      ..setZonePaymentMethods(const ['cash', 'card'])
      ..selectPaymentByBrand('cash');
    await tester.pump();
    return booking;
  }

  Future<void> order(WidgetTester tester) async {
    await tester.tap(find.text('Select Movera'));
    for (var i = 0; i < 28; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SetPickupPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final chip = find.byType(RideProfileChip);

  testWidgets('switched: Business and its method', (tester) async {
    final booking = await open(tester);
    await tester.tap(chip);
    await tester.pump();
    await order(tester);
    expect(booking.orders, [('card:pm_visa', 'business')]);
  });

  testWidgets('there and back: Personal and its method', (tester) async {
    final booking = await open(tester);
    await tester.tap(chip);
    await tester.tap(chip);
    await tester.tap(chip);
    await tester.tap(chip);
    await tester.pump();
    await order(tester);
    expect(booking.orders, [('cash', null)]);
  });

  testWidgets('ordered while the switch waits: what was shown', (tester) async {
    final late = Completer<String?>();
    RideProfileSwitcher.debugMethodOf = (_) => late.future;
    final booking = await open(tester);
    await tester.tap(chip);
    await tester.pump();
    await tester.tap(find.text('Select Movera'));
    late.complete('card:pm_visa');
    for (var i = 0; i < 28; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(booking.orders, [('cash', null)]);
  });

  testWidgets('a default that comes late never replaces a chosen method', (
    tester,
  ) async {
    final store = _LateStore();
    final s = await selection(tester, store: store);
    addTearDown(s.dispose);
    final read = s.restoreDefaultPayment();
    s.selectPayment(
      s.payments().indexWhere((item) => item.brand == 'card:pm_visa'),
    );
    store.answer.complete('cash');
    await read;
    expect(s.selectedPaymentItem()!.brand, 'card:pm_visa');
  });
}
