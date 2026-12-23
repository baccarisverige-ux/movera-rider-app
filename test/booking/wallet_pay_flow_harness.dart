import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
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

import 'card_check_booking_test.dart' show FakeConfirmer;

/// W2 shared harness (not a test): Choose a ride → Set pickup → Confirm
/// with Apple Pay (iPhone) or Google Pay (Android), the wallet sheet faked.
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

class _NoAgreementReads implements WalletAgreementRepository {
  _NoAgreementReads(this.reads);
  final List<String> reads;
  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  }) async {
    reads.add(method);
    throw StateError('the agreement is turned off: never read');
  }
}

typedef SheetAnswer = ({String? paymentMethodId, bool cancelled});

const sheetOk = (paymentMethodId: 'pm_wallet_1', cancelled: false);
const sheetCancelled = (paymentMethodId: null, cancelled: true);
const sheetFailed = (paymentMethodId: null, cancelled: false);

/// POST /trips answers in order (each thrown; none left = 'stop here').
class WalletBooking extends BookingController {
  WalletBooking(this.answers, {this.sheet = sheetOk, CardActionConfirmer? c})
    : confirmer = c ?? FakeConfirmer();

  final List<Object> answers;
  SheetAnswer sheet;
  final CardActionConfirmer confirmer;
  final log = <String>[];
  final sheets = <(Money, String)>[];
  final agreementReads = <String>[];
  Money? _pm;

  @override
  CardActionConfirmer get cardActionConfirmer => confirmer;

  @override
  WalletAgreementRepository get walletAgreements =>
      _NoAgreementReads(agreementReads);

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        sheets.add((amount, label));
        log.add('sheet');
        return sheet;
      };

  @override
  void useWalletSheetPaymentMethod(
    String method,
    String paymentMethodId,
    Money amount,
  ) {
    _pm = amount;
    log.add('pm:$method:$paymentMethodId');
  }

  @override
  bool walletPaymentMethodFits(String method, Money amount) =>
      _pm?.amountMinor == amount.amountMinor;

  bool payReady = true;
  final availabilityAsks = <(String, String)>[];

  @override
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async {
    availabilityAsks.add((method, zoneId));
    return payReady;
  }

  @override
  void clearCardCheckKeepingWalletPaymentMethod() => log.add('clear-keep');

  @override
  void useWalletAgreement(int version, String method) => log.add('agree');

  @override
  void clearCardCheck() {
    _pm = null;
    log.add('clear');
  }

  @override
  void useCardCheck(String paymentIntentId) =>
      log.add('check:$paymentIntentId');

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
    log.add('POST:$paymentMethod');
    throw answers.isEmpty ? StateError('stop here') : answers.removeAt(0);
  }

  List<String> get posts => log.where((l) => l.startsWith('POST')).toList();
}

ApiError walletRefusal(String reason, {List<String>? details}) => ApiError(
  code: 'conflict',
  message: 'm',
  statusCode: 402,
  reason: reason,
  details: details,
);

ApiError priceAsk() => const ApiError(
  code: 'conflict',
  message: 'm',
  statusCode: 409,
  reason: 'price_changed_ask',
  details: ['fresh:26900 SEK'],
);

Future<void> settle(WidgetTester tester, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The wallet flow tests for one phone ([platform]) and its wallet
/// ([brand] on Choose a ride, [wire] in contract words).
void walletPayFlowTests({
  required TargetPlatform platform,
  required String brand,
  required String wire,
}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<RideSelectionController> selection(WidgetTester tester) async {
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
      savedCards: SavedCardsController(store: MemorySavedCardsStore(const [])),
    );
    await tester.runAsync(s.loadSavedCards);
    return s;
  }

  Future<void> confirm(
    WidgetTester tester,
    RideSelectionController s,
    WalletBooking booking, {
    int wait = 30,
    void Function()? beforeConfirm,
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
    await settle(tester, 5);
    // The zone lists the phone's wallet (the test zone config does not).
    s.setZonePaymentMethods(const ['cash', 'card', 'apple_pay', 'google_pay']);
    s.selectPaymentByBrand(brand);
    await tester.pump();
    expect(s.selectedPaymentItem()?.brand, brand);
    await tester.tap(find.text('Select Movera'));
    await settle(tester, 28);
    expect(find.byType(SetPickupPage), findsOneWidget);
    beforeConfirm?.call();
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await settle(tester, wait);
  }

  Future<void> onPhone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  testWidgets('$wire: the sheet first (label + ride price, never the hold), '
      'then POST with its pm_; no agreement read', (tester) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([]);
      await confirm(tester, s, booking);
      expect(booking.sheets, hasLength(1));
      final (amount, label) = booking.sheets.single;
      expect(amount.amountMinor, 25900);
      expect(amount.currency, 'SEK');
      expect(label, 'Movera ride (estimate)');
      expect(
        booking.log,
        containsAllInOrder(['sheet', 'pm:$wire:pm_wallet_1', 'POST:$brand']),
      );
      expect(booking.agreementReads, isEmpty);
      expect(booking.log, isNot(contains('agree')));
      // Fable S4: asked for this wallet with the trip zone's id.
      expect(booking.availabilityAsks, isNotEmpty);
      expect(booking.availabilityAsks.first.$1, wire);
      expect(booking.availabilityAsks.first.$2, isNotEmpty);
    });
  });

  testWidgets('$wire: sheet closed = nothing booked, no text, method kept', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([], sheet: sheetCancelled);
      await confirm(tester, s, booking);
      expect(booking.posts, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const ValueKey('declined-sheet')), findsNothing);
      expect(find.byType(SetPickupPage), findsNothing);
      expect(s.selectedPaymentItem()?.brand, brand);
    });
  });

  testWidgets('$wire: sheet failed = D15 declined sheet, nothing booked', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([], sheet: sheetFailed);
      await confirm(tester, s, booking);
      expect(booking.posts, isEmpty);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('declined-close')));
      await settle(tester, 10);
      expect(find.byType(SetPickupPage), findsNothing);
    });
  });

  testWidgets('$wire: 402 payment_declined = D15 declined sheet', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([walletRefusal('payment_declined')]);
      await confirm(tester, s, booking);
      expect(booking.posts, hasLength(1));
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
    });
  });

  testWidgets('$wire: 402 action = the bank check, ONE repeat, ONE sheet', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final confirmer = FakeConfirmer();
      final booking = WalletBooking([
        walletRefusal(
          'payment_action_required',
          details: const ['paymentIntentId:pi_3Wallet'],
        ),
      ], c: confirmer);
      await confirm(tester, s, booking);
      expect(confirmer.calls, ['pi_3Wallet']);
      expect(booking.log, contains('check:pi_3Wallet'));
      expect(booking.posts, hasLength(2));
      expect(booking.sheets, hasLength(1));
    });
  });

  testWidgets('$wire: wallet not set up on the phone: the row is hidden', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      addTearDown(s.dispose);
      final booking = WalletBooking([])..payReady = false;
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
      s.setZonePaymentMethods(const [
        'cash',
        'card',
        'apple_pay',
        'google_pay',
      ]);
      await settle(tester, 5);
      expect(s.platformPayReady, isFalse);
      expect(s.payments().map((p) => p.brand), isNot(contains(brand)));
    });
  });

  testWidgets('$wire: pin confirmed in another zone: asked again before '
      'the sheet; not ready = no sheet, no POST, the payment choice', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([]);
      addTearDown(RiderZones.useSamples);
      var asksBefore = 0;
      await confirm(
        tester,
        s,
        booking,
        beforeConfirm: () {
          asksBefore = booking.availabilityAsks.length;
          // The pin's place now belongs to another zone (new id), and the
          // wallet is not ready there.
          RiderZones.useServer(const [
            RiderZone(
              id: 'Z-OTHER',
              currency: 'SEK',
              timeZone: 'Europe/Stockholm',
              south: 55.0,
              west: 10.5,
              north: 69.2,
              east: 24.3,
              names: {'en': 'Other'},
              country: 'SE',
            ),
          ]);
          booking.payReady = false;
        },
      );
      expect(asksBefore, greaterThan(0));
      expect(booking.availabilityAsks.length, greaterThan(asksBefore));
      expect(booking.sheets, isEmpty);
      expect(booking.posts, isEmpty);
      expect(find.byType(SetPickupPage), findsNothing);
    });
  });

  testWidgets('$wire: a price ask repeat opens a sheet with the higher price', (
    tester,
  ) async {
    await onPhone(() async {
      final s = await selection(tester);
      final booking = WalletBooking([priceAsk()]);
      await confirm(tester, s, booking);
      final yes = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.endsWith('-price-accept'),
      );
      expect(yes, findsOneWidget);
      await tester.tap(yes);
      await settle(tester);
      expect(booking.posts, hasLength(2));
      expect(booking.sheets.map((sheet) => sheet.$1.amountMinor), [
        25900,
        26900,
      ]);
    });
  });
}
