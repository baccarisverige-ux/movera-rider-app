// Fable research M1 (contract.json#cardPayments.holdShown, PSD2 art. 75):
// a card booking sent cardHoldShown = the hold the rider saw above Confirm on
// Set pickup. Owner 2026-12-23 (decision 182): it is not shown there any more,
// so the booking tells none (the server then holds without that check), except
// 0 when the screen says "Nothing more to pay": the wallet covers it all.
// When the real hold is higher the server answers 409
// card_hold_changed (nothing booked, nothing held): the rider is told in the
// contract's words, Choose your ride is priced again and the next booking
// sends the new hold. A cash booking sends none and shows no line. Driven on
// the real SelectRide screen against a movera-server stand-in (POST /quotes),
// like test/promotions/discount_not_available_test.dart.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

const _total = 20000;

/// movera-server stand-in: every economy quote costs [_total] and, in a
/// zone with card payments on, carries cardHold [hold].
class _Server {
  _Server({this.total = _total, this.hold = 23000});

  final int total;
  int hold;
  int quoteRounds = 0;
  int _n = 0;

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      quoteRounds++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            {
              'quoteId': 'qte_${++_n}',
              'categoryId': category,
              'total': {
                'amountMinor': category == 'economy' ? total : total + 9000,
                'currency': 'SEK',
              },
              'fareLines': <Object>[],
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
              'cardHold': {
                'amount': {'amountMinor': hold, 'currency': 'SEK'},
              },
            },
        ],
      });
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
}

/// Records the ride-now booking. With [refuseNext] the first one is refused
/// as the server refuses a hold above the one shown; otherwise the test
/// stops there (Finding is not under test).
class _Booking extends BookingController {
  _Booking({this.refuseNext = false, this.onRefused});

  final VoidCallback? onRefused;
  final List<String?> askedQuoteIds = [];
  final List<Money?> holdsShown = [];
  final List<String> methods = [];
  bool refuseNext;

  /// The server's own sum (src/trips/service.ts:141-149): the card pays what
  /// the wallet does not, 20 % more is held; a hold told as seen that is
  /// lower is refused before anything is held.
  ({int total, int wallet})? server;
  final List<int> held = [];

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
    askedQuoteIds.add(quoteId);
    holdsShown.add(cardHoldShown);
    methods.add(paymentMethod);
    if (server case (:final total, :final wallet)?) {
      final hold = ((total - wallet).clamp(0, total) * 12 + 9) ~/ 10;
      if (cardHoldShown != null && hold > cardHoldShown.amountMinor) {
        throw ApiError(
          code: 'conflict',
          message: 'The amount held on your card changed.',
          statusCode: 409,
          reason: 'card_hold_changed',
          details: ['cardHold:$hold'],
        );
      }
      held.add(hold);
    }
    if (refuseNext) {
      refuseNext = false;
      onRefused?.call();
      throw ApiError(
        code: 'conflict',
        message: 'The amount reserved on your card has changed.',
        statusCode: 409,
        reason: 'card_hold_changed',
        details: const ['cardHold:24000'],
      );
    }
    throw StateError('stop here');
  }
}

Future<void> _settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _line = find.byKey(const ValueKey('card-hold-shown'));
final _changed = find.byKey(const ValueKey('booking-card-hold-changed'));

/// Select, then (on Set pickup) no hold line, then Confirm.
Future<void> _bookNow(WidgetTester tester) async {
  await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
  await _settle(tester, 30);
  // Owner 2026-12-23 (decisions 131 and 182): never on Set pickup.
  expect(find.byKey(const ValueKey('set-pickup-confirm')), findsOneWidget);
  expect(_line, findsNothing);
  expect(find.byKey(const ValueKey('card-hold-credit')), findsNothing);
  await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
  await _settle(tester, 25);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use(testLang);
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });

  Future<RideSelectionController> pumpSelectRide(
    WidgetTester tester,
    _Server server,
    _Booking booking, {
    required bool card,
  }) async {
    final api = ApiClient(
      client: server.client,
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
    );
    await tester.runAsync(AppScope.instance.savedCards.load);
    final selection = RideSelectionController(
      catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
      quotes: ApiQuoteRepository(api: api),
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    phone(tester);
    await tester.pumpWidget(
      framed(
        MaterialApp(
          locale: const Locale(testLang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          debugShowCheckedModeBanner: false,
          theme: moveraTheme(),
          home: SelectRide(
            pickupAddress: 'Sergels torg 1, Stockholm',
            destinationAddress: 'Klockarvägen 37, Södertälje',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.2411, 17.6031),
            selection: selection,
            booking: booking,
          ),
        ),
      ),
    );
    await _settle(tester, 15);
    selection.setZonePaymentMethods(const ['cash', 'card']);
    selection.selectPaymentByBrand(card ? SavedCard.demo.methodBrand : 'cash');
    await _settle(tester, 5);
    expect(
      selection.selectedPaymentItem()?.brand,
      card ? SavedCard.demo.methodBrand : 'cash',
    );
    return selection;
  }

  testWidgets('card: no hold line and no cardHoldShown (nothing was seen); '
      '409 card_hold_changed still says so and prices again', (tester) async {
    final server = _Server();
    final booking = _Booking(
      refuseNext: true,
      onRefused: () => server.hold = 24000,
    );
    final selection = await pumpSelectRide(tester, server, booking, card: true);
    final first = selection.authoritativeQuotes['economy']!;
    expect(first.cardHold, const Money(23000, 'SEK'));
    final roundsBefore = server.quoteRounds;

    await _bookNow(tester);

    expect(booking.askedQuoteIds, [first.id]);
    expect(booking.holdsShown, [null]);
    expect(booking.methods.single, SavedCard.demo.methodBrand);
    // Refused: the contract's words, nothing booked, priced again.
    expect(_changed, findsOneWidget);
    expect(find.text(L10n.current.cardHoldChanged), findsOneWidget);
    expect(find.byType(SelectRide), findsOneWidget);
    expect(server.quoteRounds, greaterThan(roundsBefore));
    final fresh = selection.authoritativeQuotes['economy']!;
    expect(fresh.id, isNot(first.id));
    expect(fresh.cardHold, const Money(24000, 'SEK'));

    // The next booking is priced again and tells no hold either.
    await _settle(tester, 30);
    await _bookNow(tester);
    expect(booking.askedQuoteIds, [first.id, fresh.id]);
    expect(booking.holdsShown.last, isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  // L-CREDIT-PART-HOLD-TEXT: the server holds ceil((total - credit) x 115 %).
  for (final (credit, hold) in [
    (50.0, 17250),
    (33.33, 19168),
    (200.0, null),
    (500.0, null),
  ]) {
    testWidgets('Movera credit $credit pays a part: the rest is held', (
      tester,
    ) async {
      final booking = _Booking();
      final selection = await pumpSelectRide(
        tester,
        _Server(),
        booking,
        card: true,
      );
      selection
        ..useWalletFirst = true
        ..setWalletBalance(credit);
      await _settle(tester, 5);
      // What the price popup would say.
      expect(
        selection.holdToAsk(
          SavedCard.demo.methodBrand,
          selection.authoritativeQuotes['economy']!,
        ),
        Money(hold ?? 0, 'SEK'),
      );
      await _bookNow(tester);
      // The wallet pays it all: the screen says "Nothing more to pay", so
      // that is told; a part tells nothing, as no hold is on the screen.
      expect(booking.holdsShown, [hold == null ? const Money(0, 'SEK') : null]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('150 to pay, 150 in the wallet, gone at Confirm: nothing is held '
      'on the card, the rider is told and confirms again', (tester) async {
    final booking = _Booking()..server = (total: 15000, wallet: 0);
    final selection = await pumpSelectRide(
      tester,
      _Server(total: 15000, hold: 18000),
      booking,
      card: true,
    );
    selection
      ..useWalletFirst = true
      ..setWalletBalance(150);
    await _settle(tester, 5);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await _settle(tester, 30);
    final paid = find.textContaining(L10n.current.nothingMoreToPay);
    expect(paid, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await _settle(tester, 25);

    expect(booking.held, isEmpty, reason: 'not 180 without a question');
    expect(booking.holdsShown, [const Money(0, 'SEK')]);
    expect(_changed, findsOneWidget);
    expect(find.text(L10n.current.cardHoldChanged), findsOneWidget);
    expect(find.byType(SelectRide), findsOneWidget);

    // Priced again with what the wallet has now; a new Confirm books it.
    await _settle(tester, 30);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await _settle(tester, 30);
    expect(paid, findsNothing, reason: 'the card pays now');
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await _settle(tester, 25);
    expect(booking.holdsShown.last, isNull);
    expect(booking.held, [18000]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('credit switched off, or none: the full hold', (tester) async {
    final booking = _Booking();
    final selection = await pumpSelectRide(
      tester,
      _Server(),
      booking,
      card: true,
    );
    selection
      ..useWalletFirst = false
      ..setWalletBalance(50);
    await _settle(tester, 5);
    expect(
      selection.holdToAsk(
        SavedCard.demo.methodBrand,
        selection.authoritativeQuotes['economy']!,
      ),
      const Money(23000, 'SEK'),
    );
    await _bookNow(tester);
    expect(booking.holdsShown, [null]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('cash: no hold line and no cardHoldShown', (tester) async {
    final server = _Server();
    final booking = _Booking();
    await pumpSelectRide(tester, server, booking, card: false);

    await _bookNow(tester);

    expect(booking.methods.single, 'cash');
    expect(booking.holdsShown, [null]);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
