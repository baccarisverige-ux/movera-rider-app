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

/// Payment screens D-4b commit 2 on Choose a ride → Set pickup → Confirm
/// (contract.json#cardPayments.walletAgreement): an Apple Pay ride reads
/// the agreement first (R2), asks only when not accepted, sends the
/// version with the booking (R4); a dismissed sheet sends nothing and says
/// nothing (R6); an unread agreement books nothing (R3); a refused version
/// is read again, asked once more and resent once, a second refusal says
/// the server's text (R5); pay in car and card never read it (R10).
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
  void clearCardCheck() => log.add('clear');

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

  Future<void> settle(WidgetTester tester, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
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
  final agree = find.byKey(const ValueKey('wallet-agreement-agree'));

  testWidgets('not accepted: the sheet first, nothing sent until Agree; then '
      'the version goes with the booking (R2, R4)', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1New]);
      final booking = _Booking([], agreements);
      await confirm(tester, s, booking);
      expect(sheet, findsOneWidget);
      expect(find.text('Agreement v1'), findsOneWidget);
      expect(booking.posts, isEmpty, reason: 'agreement first');
      expect(find.byKey(const ValueKey('confirming-ride-sheet')), findsNothing);
      expect(agreements.reads.single.$1, 'apple_pay');
      expect(agreements.reads.single.$2, isNotEmpty, reason: 'the ride zone');
      await tester.tap(agree);
      await settle(tester);
      expect(booking.log.sublist(booking.log.indexOf('agree:apple_pay:v1')), [
        'agree:apple_pay:v1',
        'POST:apple',
        ...booking.log.sublist(booking.log.indexOf('POST:apple') + 1),
      ]);
      expect(booking.posts, ['POST:apple']);
    });
  });

  testWidgets('accepted: no sheet, the version still sent', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1Done]);
      final booking = _Booking([], agreements);
      await confirm(tester, s, booking);
      expect(sheet, findsNothing);
      expect(
        booking.log,
        containsAllInOrder(['agree:apple_pay:v1', 'POST:apple']),
      );
      expect(agreements.reads, hasLength(1));
    });
  });

  testWidgets('dismissed: nothing sent, no text, the method unchanged (R6)', (
    tester,
  ) async {
    await onIphone(() async {
      final s = await selection(tester);
      final booking = _Booking([], _Agreements([_v1New]));
      await confirm(tester, s, booking);
      await tester.tapAt(const Offset(195, 40));
      await settle(tester);
      expect(booking.posts, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(SetPickupPage), findsNothing);
      expect(s.selectedPaymentItem()?.brand, 'apple');
      expect(booking.log, contains('clear'));
    });
  });

  testWidgets(
    'unread (network): nothing booked, the booking\'s own text (R3)',
    (tester) async {
      await onIphone(() async {
        final s = await selection(tester);
        final booking = _Booking(
          [],
          _Agreements([const ApiError(code: 'NETWORK', message: 'offline')]),
        );
        await confirm(tester, s, booking);
        expect(sheet, findsNothing);
        expect(booking.posts, isEmpty);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(s.selectedPaymentItem()?.brand, 'apple');
      });
    },
  );

  testWidgets('unread (malformed answer): nothing booked', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final booking = _Booking(
        [],
        _Agreements([const FormatException('wallet_agreement_answer')]),
      );
      await confirm(tester, s, booking);
      expect(booking.posts, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  testWidgets('400 payment_method_not_available from the GET: that reason\'s '
      'text, nothing booked, the method not changed silently', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final booking = _Booking(
        [],
        _Agreements([_refused('payment_method_not_available', status: 400)]),
      );
      await confirm(tester, s, booking);
      expect(booking.posts, isEmpty);
      expect(sheet, findsNothing);
      expect(s.selectedPaymentItem()?.brand, 'apple');
    });
  });

  testWidgets('409 outdated: read again, the new text asked, ONE resend (R5)', (
    tester,
  ) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1Done, _v2New]);
      final booking = _Booking([
        _refused('wallet_agreement_outdated'),
      ], agreements);
      await confirm(tester, s, booking);
      expect(sheet, findsOneWidget);
      expect(find.text('Agreement v2'), findsOneWidget);
      await tester.tap(agree);
      await settle(tester);
      expect(booking.posts, hasLength(2));
      expect(booking.log.where((l) => l.startsWith('agree')), [
        'agree:apple_pay:v1',
        'agree:apple_pay:v2',
      ]);
      expect(agreements.reads, hasLength(2));
    });
  });

  testWidgets('a second refusal: the server\'s text, nothing more sent', (
    tester,
  ) async {
    await onIphone(() async {
      final s = await selection(tester);
      final booking = _Booking([
        _refused('wallet_agreement_required', status: 400),
        _refused(
          'wallet_agreement_outdated',
          message:
              'The payment agreement has changed. Read it and accept '
              'it again.',
        ),
      ], _Agreements([_v1Done]));
      await confirm(tester, s, booking, settle: 40);
      expect(booking.posts, hasLength(2));
      expect(
        find.text(
          'The payment agreement has changed. Read it and accept it again.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SetPickupPage), findsNothing);
    });
  });

  testWidgets('the second sheet dismissed: one POST only', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final booking = _Booking([
        _refused('wallet_agreement_outdated'),
      ], _Agreements([_v1Done, _v2New]));
      await confirm(tester, s, booking);
      expect(sheet, findsOneWidget);
      // Behind the second sheet: D15 from the first pass (veil + Set
      // pickup), nothing else.
      expect(find.byKey(const ValueKey('d15-overlay')), findsOneWidget);
      expect(find.byType(SetPickupPage), findsOneWidget);
      await tester.tapAt(const Offset(195, 40));
      await settle(tester);
      expect(booking.posts, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
      // Dismissed: Set pickup and its D15 are closed; Choose a ride shows.
      expect(find.byKey(const ValueKey('d15-overlay')), findsNothing);
      expect(find.byType(SetPickupPage), findsNothing);
      expect(find.text('Select Movera'), findsOneWidget);
    });
  });

  testWidgets('F1: the screen goes while the agreement is read: nothing '
      'sent, the agreement cleared', (tester) async {
    await onIphone(() async {
      final s = await selection(tester);
      final gate = Completer<WalletAgreement>();
      final booking = _Booking([], _Agreements([gate]));
      await confirm(tester, s, booking, settle: 5);
      expect(booking.posts, isEmpty);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      gate.complete(_v1Done);
      await settle(tester);
      expect(booking.posts, isEmpty);
      expect(booking.log, containsAllInOrder(['agree:apple_pay:v1', 'clear']));
      expect(booking.log.last, 'clear');
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a price ask repeat in the same flow: no new GET, no new sheet', (
    tester,
  ) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1New]);
      final booking = _Booking([
        ApiError(
          code: 'conflict',
          message: 'm',
          statusCode: 409,
          reason: 'price_changed_ask',
          details: const ['freshTotal:{"amountMinor":26900,"currency":"SEK"}'],
        ),
      ], agreements);
      await confirm(tester, s, booking);
      await tester.tap(agree);
      await settle(tester);
      // The price popup: yes; the repeat goes out in the same flow.
      final yes = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.endsWith('-price-accept'),
      );
      expect(yes, findsOneWidget);
      await tester.tap(yes);
      await settle(tester);
      expect(booking.posts, hasLength(2));
      expect(agreements.reads, hasLength(1));
      expect(booking.log.where((l) => l.startsWith('agree')).toSet(), {
        'agree:apple_pay:v1',
      });
    });
  });

  testWidgets('a second booking flow reads again (one step per flow)', (
    tester,
  ) async {
    await onIphone(() async {
      final s = await selection(tester);
      final agreements = _Agreements([_v1Done]);
      final booking = _Booking([], agreements);
      await confirm(tester, s, booking);
      await settle(tester, 60);
      await tester.tap(find.text('Select Movera'));
      await settle(tester, 28);
      await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
      await settle(tester, 30);
      expect(agreements.reads, hasLength(2));
      expect(booking.posts, hasLength(2));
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
      });
    });
  }
}
