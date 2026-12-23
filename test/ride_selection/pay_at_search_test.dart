import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../booking/card_check_booking_test.dart' show FakeConfirmer, pi;
import '../booking/wallet_pay_flow_harness.dart';

/// Owner decision 2026-12-20: the payment (Apple / Google Pay sheet, card
/// hold, bank check) starts on the Searching look, not on Set pickup.
/// Tap → Searching → the sheet over it → POST /trips → Finding your driver.
final _searching = find.byKey(const ValueKey('held-searching'));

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

/// The wallet sheet is the real [FakePlatformPaySheet]; every step records
/// whether the Searching look was on screen at that moment.
class _SearchBooking extends WalletBooking {
  _SearchBooking(
    super.answers, {
    PlatformPayResult result = const PlatformPaySucceeded('pm_wallet_1'),
    super.c,
  }) : platformSheet = _SeeingSheet(result);

  final _SeeingSheet platformSheet;

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        log.add('sheet');
        sheets.add((amount, label));
        return walletSheetAnswerOf(
          await platformSheet.paymentMethodFor(
            amount: amount,
            label: label,
            currency: amount.currency,
          ),
        );
      };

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
  }) {
    log.add(_searching.evaluate().isEmpty ? 'no-search' : 'searching');
    return super.submitFinding(
      pickupAddress: pickupAddress,
      destinationAddress: destinationAddress,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      destinationLat: destinationLat,
      destinationLng: destinationLng,
      rideType: rideType,
      price: price,
      paymentMethod: paymentMethod,
    );
  }
}

class _SeeingSheet extends FakePlatformPaySheet {
  _SeeingSheet(PlatformPayResult result) : super(result: result);
  final seen = <bool>[];

  @override
  Future<PlatformPayResult> paymentMethodFor({
    required Money amount,
    required String label,
    required String currency,
  }) {
    seen.add(_searching.evaluate().isNotEmpty);
    return super.paymentMethodFor(
      amount: amount,
      label: label,
      currency: currency,
    );
  }
}

const _visa = SavedCard(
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
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<RideSelectionController> selection(
    WidgetTester tester, {
    required bool cards,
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
      flags: const FeatureFlags(),
      savedCards: SavedCardsController(
        store: MemorySavedCardsStore(cards ? const [_visa] : const []),
      ),
    );
    await tester.runAsync(s.loadSavedCards);
    return s;
  }

  /// Choose a ride → Set pickup → Confirm with [brand]; [wait] × 100 ms.
  Future<RideSelectionController> confirm(
    WidgetTester tester,
    WalletBooking booking, {
    String brand = 'apple',
    int wait = 30,
  }) async {
    final s = await selection(tester, cards: brand.startsWith('card'));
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
    await settle(tester, 5);
    s.setZonePaymentMethods(const ['cash', 'card', 'apple_pay', 'google_pay']);
    s.selectPaymentByBrand(brand);
    await tester.pump();
    expect(s.selectedPaymentItem()?.brand, brand);
    await tester.tap(find.text('Select Movera'));
    await settle(tester, 28);
    expect(find.byType(SetPickupPage), findsOneWidget);
    expect(_searching, findsNothing, reason: 'nothing before the tap');
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await settle(tester, wait);
    return s;
  }

  Future<void> onIphone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('FakePlatformPaySheet: Searching is on screen when '
      'paymentMethodFor is called', (tester) async {
    await onIphone(() async {
      final booking = _SearchBooking([]);
      await confirm(tester, booking);
      expect(booking.platformSheet.calls, hasLength(1));
      expect(booking.platformSheet.seen, [true]);
      expect(find.byKey(const ValueKey('set-pickup-pin')), findsNothing);
    });
  });

  testWidgets('the order: tap → Searching → sheet → POST /trips (Searching '
      'still under it)', (tester) async {
    await onIphone(() async {
      final booking = _SearchBooking([]);
      await confirm(tester, booking);
      expect(
        booking.log,
        containsAllInOrder([
          'sheet',
          'pm:apple_pay:pm_wallet_1',
          'searching',
          'POST:apple',
        ]),
      );
      expect(booking.log, isNot(contains('no-search')));
    });
  });

  testWidgets('sheet cancelled: back to Choose a ride, nothing sent', (
    tester,
  ) async {
    await onIphone(() async {
      final booking = _SearchBooking([], result: const PlatformPayCancelled());
      final s = await confirm(tester, booking);
      expect(booking.posts, isEmpty);
      expect(_searching, findsNothing);
      expect(find.byType(SetPickupPage), findsNothing);
      expect(find.text('Select Movera'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(s.selectedPaymentItem()?.brand, 'apple');
    });
  });

  testWidgets('sheet failed: the declined sheet over Searching, no POST', (
    tester,
  ) async {
    await onIphone(() async {
      final booking = _SearchBooking([], result: const PlatformPayFailed());
      await confirm(tester, booking);
      expect(booking.posts, isEmpty);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(_searching, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('declined-close')));
      await settle(tester, 10);
      expect(find.byType(SetPickupPage), findsNothing);
    });
  });

  testWidgets('402 payment_declined: the declined sheet over Searching', (
    tester,
  ) async {
    await onIphone(() async {
      final booking = _SearchBooking([walletRefusal('payment_declined')]);
      await confirm(tester, booking);
      expect(booking.posts, hasLength(1));
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(_searching, findsOneWidget);
    });
  });

  testWidgets('card: Searching first, the bank check over it, ONE repeat', (
    tester,
  ) async {
    final confirmer = FakeConfirmer();
    final booking = _SearchBooking([
      walletRefusal(
        'payment_action_required',
        details: const ['paymentIntentId:$pi'],
      ),
    ], c: confirmer);
    await confirm(tester, booking, brand: 'card:pm_visa');
    expect(booking.sheets, isEmpty, reason: 'no wallet sheet for a card');
    expect(confirmer.calls, [pi]);
    expect(booking.posts, ['POST:card:pm_visa', 'POST:card:pm_visa']);
    expect(booking.log, isNot(contains('no-search')));
    expect(
      booking.log.where((l) => l == 'searching'),
      hasLength(2),
      reason: 'Searching under the first POST and the repeat',
    );
  });

  testWidgets('Pay in car: sent at once, before anything is painted', (
    tester,
  ) async {
    final booking = _SearchBooking([]);
    await confirm(tester, booking, brand: 'cash', wait: 3);
    expect(booking.posts, ['POST:cash']);
    expect(booking.log, contains('no-search'));
    expect(booking.log, isNot(contains('searching')));
    expect(find.byKey(const ValueKey('d15-overlay')), findsNothing);
    await settle(tester, 20);
  });
}
