import 'dart:async';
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
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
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

/// Payment screens D-4b on Choose a ride → Set pickup → Confirm, after W2
/// (contract v0.18.229 walletAgreement.required false, owner 2026-12-18
/// "No need for this agreement"): no Apple Pay / Google Pay ride reads or
/// asks the agreement any more (the step, sheet and repository stay, Rule
/// 21); a refusal if the server ever turns the rule back on says the
/// server's text; pay in car and card never read it (R10).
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

class _Agreements implements WalletAgreementRepository {
  _Agreements(this.answers);
  final List<Object> answers;
  final reads = <(String, String)>[];

  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async {
    reads.add((method, zoneId));
    final answer = answers.length > 1 ? answers.removeAt(0) : answers.first;
    if (answer is WalletAgreement) return answer;
    if (answer is Completer<WalletAgreement>) return answer.future;
    throw answer;
  }
}

/// POST /trips answers in order (each thrown); records every request and
/// what the flow handed over before it.
class _Booking extends BookingController {
  _Booking(this.answers, this.agreements);

  final List<Object> answers;
  final _Agreements agreements;
  final log = <String>[];

  @override
  WalletAgreementRepository get walletAgreements => agreements;

  @override
  void useWalletAgreement(int version, String method) =>
      log.add('agree:$method:v$version');

  @override
  void clearCardCheck() {
    _pm = false;
    log.add('clear');
  }

  bool _pm = false;

  // W2: the wallet sheet answers at once with a pm_.
  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        log.add('sheet');
        return (paymentMethodId: 'pm_w', cancelled: false);
      };

  @override
  void useWalletSheetPaymentMethod(
    String method,
    String paymentMethodId,
    Money amount,
  ) => _pm = true;

  @override
  bool walletPaymentMethodFits(String method, Money amount) => _pm;

  // Fable M2: the agreement GET is read for the zone's key only (here
  // faked as available); no agreement sheet.
  @override
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async => true;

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

const _v1New = WalletAgreement(
  version: 1,
  text: 'Agreement v1',
  accepted: false,
);
const _v1Done = WalletAgreement(
  version: 1,
  text: 'Agreement v1',
  accepted: true,
);
const _v2New = WalletAgreement(
  version: 2,
  text: 'Agreement v2',
  accepted: false,
);

ApiError _refused(String reason, {int status = 409, String message = 'm'}) =>
    ApiError(
      code: status == 400 ? 'invalid_request' : 'conflict',
      message: message,
      statusCode: status,
      reason: reason,
    );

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
      savedCards: SavedCardsController(
        store: MemorySavedCardsStore(const [visa]),
      ),
    );
    await tester.runAsync(s.loadSavedCards);
    return s;
  }

  /// Opens Choose a ride on an iPhone, picks [method], Select → Confirm.
  Future<void> confirm(
    WidgetTester tester,
    RideSelectionController s,
    _Booking booking, {
    String method = 'apple',
    int settle = 30,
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

  Future<void> onIphone(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  final sheet = find.byKey(const ValueKey('wallet-agreement-sheet'));

  testWidgets('Apple Pay: no agreement read, no agreement sheet, nothing '
      'agreed; the booking goes out (required false)', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1New]);
      final booking = _Booking([], agreements);
      await confirm(tester, s, booking);
      expect(agreements.reads, isEmpty);
      expect(sheet, findsNothing);
      expect(booking.log.where((l) => l.startsWith('agree')), isEmpty);
      expect(booking.posts, ['POST:apple']);
    });
  });

  testWidgets('a refusal if the rule comes back: the server\'s text, one '
      'POST, nothing read', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1Done, _v2New]);
      final booking = _Booking([
        _refused(
          'wallet_agreement_outdated',
          message:
              'The payment agreement has changed. Read it and accept '
              'it again.',
        ),
      ], agreements);
      await confirm(tester, s, booking, settle: 40);
      expect(booking.posts, hasLength(1));
      expect(agreements.reads, isEmpty);
      expect(
        find.text(
          'The payment agreement has changed. Read it and accept it again.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SetPickupPage), findsNothing);
    });
  });

  for (final method in ['cash', 'card:pm_visa']) {
    testWidgets('$method: no GET, no sheet, no agreement (R10)', (
      tester,
    ) async {
      await onIphone(() async {
        final s = await selection(tester);
        final agreements = _Agreements([_v1New]);
        final booking = _Booking([], agreements);
        await confirm(tester, s, booking, method: method);
        expect(agreements.reads, isEmpty);
        expect(sheet, findsNothing);
        expect(booking.posts, ['POST:$method']);
        expect(booking.log.where((l) => l.startsWith('agree')), isEmpty);
        expect(booking.log, isNot(contains('sheet')));
      });
    });
  }
}
