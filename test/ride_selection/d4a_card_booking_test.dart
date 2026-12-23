import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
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

import '../booking/card_check_booking_test.dart'
    show FakeConfirmer, apiError, pi;

/// Payment screens D-4a on Choose a ride → Set pickup (owner video D15 v2):
/// a card booking shows the veil, the spinner, the loading line and
/// "Confirming your ride"; 402 payment_declined (or a failed bank check) =
/// the declined sheet; payment_action_required = P3's bank check and ONE
/// repeat; 429 card_attempts_blocked = its text with Pay in car offered; a
/// pay-in-car booking is exactly as before; card off = no path at all.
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

/// Answers POST /trips in order: an [Object] is thrown, a [Completer]'s
/// future is awaited (then thrown or returned); records every request.
class _ScriptedBooking extends BookingController {
  _ScriptedBooking(this.answers, {CardActionConfirmer? confirmer})
    : confirmer = confirmer ?? FakeConfirmer();

  final List<Object> answers;
  final CardActionConfirmer confirmer;
  final methods = <String>[];
  final cardChecks = <String>[];

  @override
  CardActionConfirmer get cardActionConfirmer => confirmer;

  @override
  void useCardCheck(String paymentIntentId) => cardChecks.add(paymentIntentId);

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
    methods.add(paymentMethod);
    final answer = answers.isEmpty
        ? StateError('stop here')
        : answers.removeAt(0);
    final value = answer is Completer<Object> ? await answer.future : answer;
    throw value;
  }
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
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<RideSelectionController> selection(
    WidgetTester tester, {
    bool card = true,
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
        store: MemorySavedCardsStore(const [visa]),
      ),
    );
    // Card OFF in production: the zone lists pay in car only.
    s.setZonePaymentMethods(card ? const ['cash', 'card'] : const ['cash']);
    await tester.runAsync(s.loadSavedCards);
    if (card) s.selectPaymentByBrand('card:pm_visa');
    return s;
  }

  Future<void> openAndConfirm(
    WidgetTester tester,
    RideSelectionController s,
    _ScriptedBooking booking, {
    int settle = 40,
    String method = 'card:pm_visa',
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
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // SelectRide reads the zone's methods again on open; choose again.
    s.selectPaymentByBrand(method);
    await tester.pump();
    expect(s.selectedPaymentItem()?.brand, method);
    await tester.tap(find.text('Select Movera'));
    for (var i = 0; i < 28; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(SetPickupPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    for (var i = 0; i < settle; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'card booking (owner 2026-12-20): the Searching look at once, map zoomed out, no pin or Set pickup sheet; Confirm not pressable',
    (tester) async {
      final s = await selection(tester);
      expect(s.selectedPaymentItem()?.brand, 'card:pm_visa');
      final gate = Completer<Object>();
      final booking = _ScriptedBooking([gate]);
      await openAndConfirm(tester, s, booking, settle: 3);
      expect(find.byKey(const ValueKey('held-searching')), findsOneWidget);
      expect(find.text('Finding your driver'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('search-progress-line')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('set-pickup-pin')), findsNothing);
      // The old D15 Confirming stage is no longer used (kept in the code).
      await tester.pump(const Duration(milliseconds: 3000));
      expect(find.byKey(const ValueKey('d15-spinner')), findsNothing);
      expect(find.byKey(const ValueKey('confirming-ride-sheet')), findsNothing);
      expect(find.byKey(const ValueKey('held-searching')), findsOneWidget);
      // The Set pickup sheet is gone; Confirm cannot be tapped again.
      expect(find.byKey(const ValueKey('set-pickup-confirm')), findsNothing);
      expect(booking.methods, hasLength(1));
      gate.complete(StateError('stop here'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    },
  );

  testWidgets(
    '402 payment_declined → the declined sheet naming the card; Close → back, nothing booked',
    (tester) async {
      final s = await selection(tester);
      final booking = _ScriptedBooking([apiError('payment_declined')]);
      await openAndConfirm(tester, s, booking);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      // Over the Searching look (owner 2026-12-20).
      expect(find.byKey(const ValueKey('held-searching')), findsOneWidget);
      expect(find.text('Try another payment method'), findsOneWidget);
      expect(
        find.text(
          'Visa •••• 4242 was declined. No money was taken. Please use another payment method to continue.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('declined-close')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SetPickupPage), findsNothing);
      expect(find.byKey(const ValueKey('declined-sheet')), findsNothing);
      expect(booking.methods, hasLength(1));
    },
  );

  testWidgets('declined → "Change payment method" opens the Payment sheet', (
    tester,
  ) async {
    final s = await selection(tester);
    final booking = _ScriptedBooking([apiError('payment_declined')]);
    await openAndConfirm(tester, s, booking);
    await tester.tap(find.byKey(const ValueKey('declined-change')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(PaymentScreenPage), findsOneWidget);
    expect(booking.methods, hasLength(1));
  });

  testWidgets(
    'payment_action_required → bank check Succeeded → ONE repeat with the pi_ id, same method',
    (tester) async {
      final s = await selection(tester);
      final confirmer = FakeConfirmer();
      final booking = _ScriptedBooking([
        apiError('payment_action_required', details: ['paymentIntentId:$pi']),
        StateError('stop here'),
      ], confirmer: confirmer);
      await openAndConfirm(tester, s, booking);
      expect(confirmer.calls, [pi]);
      expect(booking.cardChecks, [pi]);
      expect(booking.methods, ['card:pm_visa', 'card:pm_visa']);
    },
  );

  testWidgets(
    'repeat refused again with action_required → declined, no second bank check, no third POST',
    (tester) async {
      final s = await selection(tester);
      final confirmer = FakeConfirmer();
      final err = apiError(
        'payment_action_required',
        details: ['paymentIntentId:$pi'],
      );
      final booking = _ScriptedBooking([err, err], confirmer: confirmer);
      await openAndConfirm(tester, s, booking);
      expect(confirmer.calls, [pi]);
      expect(booking.methods, hasLength(2));
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
    },
  );

  for (final (name, result, sheet) in [
    ('Failed', const CardActionFailed(), true),
    ('CouldNotStart', const CardActionCouldNotStart(), true),
    ('Cancelled', const CardActionCancelledByRider(), false),
  ]) {
    testWidgets(
      'bank check $name → ${sheet ? 'declined sheet' : 'back, no text'}; one POST',
      (tester) async {
        final s = await selection(tester);
        final booking = _ScriptedBooking([
          apiError('payment_action_required', details: ['paymentIntentId:$pi']),
        ], confirmer: FakeConfirmer(result));
        await openAndConfirm(tester, s, booking);
        expect(
          find.byKey(const ValueKey('declined-sheet')),
          sheet ? findsOneWidget : findsNothing,
        );
        if (!sheet) expect(find.byType(SetPickupPage), findsNothing);
        expect(booking.methods, hasLength(1));
        expect(booking.cardChecks, isEmpty);
      },
    );
  }

  testWidgets(
    'pi missing in the 402 → declined sheet, no bank check, never a crash',
    (tester) async {
      final s = await selection(tester);
      final confirmer = FakeConfirmer();
      final booking = _ScriptedBooking([
        apiError('payment_action_required'),
      ], confirmer: confirmer);
      await openAndConfirm(tester, s, booking);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(confirmer.calls, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'repeat lost to the network → the rider is told and can confirm again',
    (tester) async {
      final s = await selection(tester);
      final booking = _ScriptedBooking([
        apiError('payment_action_required', details: ['paymentIntentId:$pi']),
        const ApiError(code: 'NETWORK', message: 'offline'),
      ]);
      await openAndConfirm(tester, s, booking);
      expect(booking.methods, hasLength(2));
      expect(booking.cardChecks, [pi]);
      expect(find.byType(SetPickupPage), findsNothing);
      expect(find.byKey(const ValueKey('declined-sheet')), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      // Confirm again (the message gone): a fresh booking, no bank check
      // carried over.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('Select Movera'));
      for (var i = 0; i < 28; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(booking.methods, hasLength(3));
      expect(booking.cardChecks, [pi]);
    },
  );

  testWidgets('429 dialog: no Pay in car when the ride does not list it', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final answer = CardAttemptsBlockedDialog.show(ctx, offerPayInCar: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card-attempts-blocked')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('card-attempts-blocked-pay-in-car')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('card-attempts-blocked-ok')));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });

  testWidgets('late bank answer after leaving: no repeat, no error', (
    tester,
  ) async {
    final s = await selection(tester);
    final confirmer = FakeConfirmer()..gate = Completer<CardActionResult>();
    final booking = _ScriptedBooking([
      apiError('payment_action_required', details: ['paymentIntentId:$pi']),
    ], confirmer: confirmer);
    await openAndConfirm(tester, s, booking, settle: 10);
    expect(confirmer.calls, [pi]);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    confirmer.gate!.complete(const CardActionSucceeded());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(booking.methods, hasLength(1));
    expect(booking.cardChecks, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '429 card_attempts_blocked → its text; Pay in car offered (listed) and chosen',
    (tester) async {
      final s = await selection(tester);
      final booking = _ScriptedBooking([
        apiError('card_attempts_blocked', status: 429),
      ]);
      await openAndConfirm(tester, s, booking);
      expect(
        find.text(
          'Too many card attempts. Choose another way to pay, or try a card again later.',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('card-attempts-blocked-pay-in-car')),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(s.selectedPaymentItem()?.brand, 'cash');
    },
  );

  testWidgets(
    'pay in car: today\'s flow — no veil, no Confirming sheet, no declined sheet',
    (tester) async {
      // A saved card is there; the ride is paid in the car.
      final s = await selection(tester);
      final gate = Completer<Object>();
      final booking = _ScriptedBooking([gate]);
      await openAndConfirm(tester, s, booking, method: 'cash');
      expect(booking.methods, ['cash']);
      expect(find.byKey(const ValueKey('d15-overlay')), findsNothing);
      // Owner 2026-12-23 (decision 248): the zoomed-out searching look here
      // too.
      expect(find.byKey(const ValueKey('held-searching')), findsOneWidget);
      expect(find.byKey(const ValueKey('confirming-ride-sheet')), findsNothing);
      gate.complete(apiError('payment_declined'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const ValueKey('declined-sheet')),
        findsNothing,
        reason: 'the card path never runs for cash',
      );
    },
  );

  testWidgets(
    'card OFF (zone lists pay in car only): no card row, so no D15 or 402 path',
    (tester) async {
      final s = await selection(tester, card: false);
      expect(s.payments().any((p) => p.brand.startsWith('card')), isFalse);
      s.selectPaymentByBrand('card:pm_visa');
      expect(s.selectedPaymentItem()?.brand, 'cash');
    },
  );
}
