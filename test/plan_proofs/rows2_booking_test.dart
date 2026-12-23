import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

const _pickup = LatLng(48.8566, 2.3522);
const _dropoff = LatLng(49.3106, 2.3522);
const first = 7930; // 79,30 €
const drop = 7920; // 79,20 €
const rise = 8150; // 81,50 €
const cent = 7931; // 79,31 € (+1 cent)

/// movera-server stand-in. Every quote costs [price] (EUR) and lives [ttl].
class _Server {
  int price = first;
  Duration ttl = const Duration(minutes: 5);
  final List<Map<String, dynamic>> quoteBodies = [];
  final List<Map<String, dynamic>> tripBodies = [];
  final Map<String, int> _totals = {};

  /// The reason POST /trips refuses with (rideCard.ts placeCardHold).
  String? refuse;
  // One count for the file: a booked quote's id is never used again.
  static int _n = 0;

  final List<Map<String, dynamic>> rescheduleBodies = [];

  /// What the real server answers (movera-server b2b9b248): a card, Apple
  /// Pay or Google Pay booking without a paymentMethodId is refused
  /// (rideCard.ts placeCardHold: 400 payment_method_required).
  static bool _refused(Map<String, dynamic> body) =>
      body['paymentMethod'] != 'cash' && body['paymentMethodId'] == null;

  /// Quotes asked by the reservation repository at booking time (they
  /// carry the payment method), as opposed to list / pin quotes.
  /// v0.18.174: the first POST /trips answers 409 price_changed_ask with
  /// this fresh total (the server booked a higher quote than the agreed).
  int? askFirstTrip;
  final List<Map<String, dynamic>> askedTripBodies = [];

  int get bookingQuotes =>
      quoteBodies.where((b) => b.containsKey('paymentMethod')).length;

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      quoteBodies.add(body);
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            () {
              final id = 'qte_${++_n}';
              final total = category == 'economy' ? price : price + 3000;
              _totals[id] = total;
              return {
                'quoteId': id,
                'cardHold': {
                  'amount': {
                    'amountMinor': (total * 12 / 10).ceil(),
                    'currency': 'EUR',
                  },
                },
                'categoryId': category,
                'total': {'amountMinor': total, 'currency': 'EUR'},
                'fareLines': <Object>[],
                'expiresAt': DateTime.now().toUtc().add(ttl).toIso8601String(),
                'pickup': body['pickup'],
                'dropoff': body['dropoff'],
                'stops': body['stops'],
                'pickupAt': body['scheduledAt'],
              };
            }(),
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/v1/trips') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final ask = askFirstTrip;
      if (ask != null) {
        askFirstTrip = null;
        askedTripBodies.add(body);
        return _json({
          'code': 'conflict',
          'message': 'The price went up. Check the new price and book again.',
          'reason': 'price_changed_ask',
          'details': ['fresh:$ask EUR', 'agreed:$first EUR'],
        }, 409);
      }
      tripBodies.add(body);
      if (refuse case final reason?) {
        return _json({
          'code': 'invalid_request',
          'message': 'This card is not one of your saved cards.',
          'reason': reason,
        }, 400);
      }
      if (_refused(body)) {
        return _json({
          'code': 'invalid_request',
          'message': 'Choose a card first.',
          'reason': 'payment_method_required',
        }, 400);
      }
      return _json({
        'tripId': 'trp_${tripBodies.length}',
        'kind': body['kind'],
        'status': 'requested',
        'version': 1,
        'categoryId': body['categoryId'],
        'scheduledAt': body['scheduledAt'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'pickup': body['pickup'],
        'dropoff': body['dropoff'],
        'stops': body['stops'],
        'fare': {'amountMinor': _totals[body['quoteId']], 'currency': 'EUR'},
        'paymentMethod': body['paymentMethod'],
      }, 201);
    }
    if (request.method == 'POST' && path.endsWith('/reschedule')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      rescheduleBodies.add(body);
      // The real one keeps the ride's own payment method (service.ts:593).
      return _json({
        ..._booked('card'),
        'version': 2,
        'fare': {'amountMinor': _totals[body['quoteId']], 'currency': 'EUR'},
      });
    }
    if (request.method == 'GET' && path == '/api/v1/trips/trp_9') {
      return _json(_booked('card'));
    }
    if (request.method == 'GET' && path == '/api/v1/rider/trips') {
      return _json({
        'items': [_booked('card')],
      });
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static Map<String, Object?> _booked(String method) => {
    'tripId': 'trp_9',
    'kind': 'scheduled',
    'status': 'requested',
    'version': 1,
    'categoryId': 'economy',
    'scheduledAt': tomorrow().toUtc().toIso8601String(),
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'pickup': {'lat': 48.8566, 'lng': 2.3522, 'address': 'Rue de Rivoli 1'},
    'dropoff': {'lat': 49.3106, 'lng': 2.3522, 'address': 'Compiègne'},
    'stops': <Object>[],
    'fare': {'amountMinor': first, 'currency': 'EUR'},
    'paymentMethod': method,
    'paymentMethodId': 'demo-visa-4242',
  };

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
}

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

Future<void> settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

DateTime tomorrow() => StockholmSchedule.clampPickup(
  StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
);

class _App {
  _App(this.selection, this.reservations);
  final RideSelectionController selection;
  final ReservationController reservations;
}

Future<_App> _pumpSelect(
  WidgetTester tester,
  _Server server, {
  DateTime? scheduledFor,
  ReservationController? reservations,
  String? editingReservationId,
  bool pickupConfirmed = false,
}) async {
  final api = ApiClient(client: server.client, env: _staging);
  final selection = RideSelectionController(
    catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
    quotes: ApiQuoteRepository(api: api),
    flags: FeatureFlags(),
    savedCards: SavedCardsController(store: MemorySavedCardsStore(_cards)),
  );
  await tester.runAsync(selection.loadSavedCards);
  addTearDown(selection.dispose);
  final res =
      reservations ??
      ReservationController(store: ApiReservationRepository(api: api));
  final booking = _Booking(
    store: BookingRepository(coordinator: BookingCoordinator(api: api)),
  );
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
          pickupAddress: 'Rue de Rivoli 1, Paris',
          pickupAlreadyConfirmed: pickupConfirmed,
          destinationAddress: 'Compiègne, Place du Palais',
          pickupPosition: _pickup,
          destinationPosition: _dropoff,
          selection: selection,
          reservations: res,
          booking: booking,
          initialScheduledFor: scheduledFor,
          // As the booked ride's page opens it (scheduled_category_gate).
          initialPaymentMethod: editingReservationId == null ? null : 'card',
          editingReservationId: editingReservationId,
        ),
      ),
    ),
  );
  await settle(tester, 15);
  return _App(selection, res);
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// Money (worker 5, 2026-12-22): what the app really sends when a ride is
/// booked for later, chosen and confirmed on the real screens. Stand-in
/// server only.
SavedCard _card(String id, String brand, String last4) => SavedCard(
  id: id,
  brand: brand,
  last4: last4,
  expMonth: 8,
  expYear: DateTime.now().year + 2,
  holder: '',
);
final _cards = [
  _card('demo-visa-4242', 'visa', '4242'),
  _card('pm_mc', 'mastercard', '4444'),
];

const _zone = ['cash', 'card', 'apple_pay', 'google_pay'];

Future<void> _onPhone(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

/// Chooses [brand] on the real Payment page, as the rider does.
Future<void> _pay(WidgetTester tester, _App app, String brand) async {
  app.selection.setZonePaymentMethods(_zone);
  app.selection.setPlatformPayReady(true);
  await settle(tester, 3);
  expect(
    app.selection.payments().map((p) => p.brand),
    contains(brand),
    reason: 'the method is offered',
  );
  if (brand == 'card:pm_mc') {
    // The test's Payment page knows one card (the demo's Visa).
    app.selection.selectPaymentByBrand(brand);
    await settle(tester, 3);
    return;
  }
  await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
  await settle(tester, 20);
  final row = find.byKey(ValueKey('payment-row-$brand'));
  expect(row, findsOneWidget, reason: 'on the Payment page');
  await tester.ensureVisible(row);
  await settle(tester, 3);
  await tester.tap(row);
  await settle(tester, 20);
  if (find
      .byKey(const ValueKey('payment-screen-close'))
      .evaluate()
      .isNotEmpty) {
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
    await settle(tester, 10);
  }
  expect(app.selection.selectedPaymentItem()?.brand, brand);
}

class _Booking extends BookingController {
  _Booking({super.store});

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async =>
          (paymentMethodId: 'pm_sheet', cancelled: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });

  List<String> texts(WidgetTester tester) => [
    for (final e in find.byType(Text).evaluate())
      ?((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()),
  ];

  /// Visa chosen, Movera credit [credit] EUR, then Set pickup.
  Future<(_App, _Server)> toSetPickup(
    WidgetTester tester, {
    double credit = 0,
    Duration ttl = const Duration(minutes: 5),
    DateTime? scheduledFor,
    String? refuse,
  }) async {
    final server = _Server()
      ..ttl = ttl
      ..refuse = refuse;
    final app = await _pumpSelect(tester, server, scheduledFor: scheduledFor);
    await _pay(tester, app, 'card:demo-visa-4242');
    app.selection
      ..walletCurrency = 'EUR'
      ..setWalletBalance(credit)
      ..useWalletFirst = credit > 0;
    tester.element(find.byType(SelectRide)).markNeedsBuild();
    await settle(tester, 5);
    debugPrint('ROW5 choose: ${texts(tester)}');
    await tester.tap(
      scheduledFor == null
          ? find.text(L10n.current.ctaSelect('Movera'))
          : find.byKey(const ValueKey('select-ride-book')),
    );
    await settle(tester, 30);
    expect(
      find.byKey(const ValueKey('set-pickup-confirm')),
      findsOneWidget,
      reason: 'set-up',
    );
    debugPrint('ROW5 pickup: ${texts(tester)}');
    return (app, server);
  }

  final reserve = find.byKey(const ValueKey('card-hold-shown'));

  group('row 5: Movera credit covers the whole price, a card is chosen', () {
    testWidgets('control, no credit: the hold is said and sent', (
      tester,
    ) async {
      await _onPhone(TargetPlatform.iOS, () async {
        final (_, server) = await toSetPickup(tester);
        final said = reserve.evaluate().length;
        await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
        await settle(tester, 30);
        await close(tester);
        expect(said, 1);
        expect(server.tripBodies.first['cardHoldShown'], {
          'amountMinor': 9516,
          'currency': 'EUR',
        });
      });
    });

    testWidgets('sent: the card with its id, credit first', (tester) async {
      await _onPhone(TargetPlatform.iOS, () async {
        final (_, server) = await toSetPickup(tester, credit: 100);
        await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
        await settle(tester, 30);
        await close(tester);
        final body = server.tripBodies.first;
        expect(body['paymentMethod'], 'card');
        expect(body['paymentMethodId'], 'demo-visa-4242');
        expect(body['walletFirst'], isTrue);
        // The rider was told of no hold: a hold is asked again, not taken.
        expect(body['cardHoldShown'], {'amountMinor': 0, 'currency': 'EUR'});
      });
    });

    // rideCard.ts:123-124: the hold is on the price less the credit; 0 =
    // nothing is held.
    testWidgets('nothing is held, so the app does not say that money is '
        'reserved on the card', (tester) async {
      await _onPhone(TargetPlatform.iOS, () async {
        await toSetPickup(tester, credit: 100);
        final said = reserve.evaluate().length;
        final instead = texts(tester).contains(L10n.current.cardHoldCredit);
        await close(tester);
        expect(said, 0);
        expect(instead, isTrue, reason: 'contract holdShownCredit');
      });
    });

    for (final (credit, said) in [(0.0, 1), (100.0, 0)]) {
      testWidgets('the price went up, credit $credit: the popup says a hold '
          '$said times', (tester) async {
        await _onPhone(TargetPlatform.iOS, () async {
          final (_, server) = await toSetPickup(
            tester,
            credit: credit,
            ttl: const Duration(seconds: 13),
          );
          server
            ..ttl = const Duration(minutes: 5)
            ..price = rise;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(seconds: 14)),
          );
          await settle(tester, 3);
          await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
          await settle(tester, 60);
          final popup = find.byKey(const ValueKey('select-ride-price-accept'));
          final open = popup.evaluate().length;
          final words = texts(tester).contains(L10n.current.cardHoldCredit);
          final seen = find
              .descendant(
                of: find.byKey(const ValueKey('select-ride-price-updated')),
                matching: find.textContaining('We reserve'),
              )
              .evaluate()
              .length;
          if (open == 1) {
            await tester.tap(popup);
            await settle(tester, 60);
          }
          await close(tester);
          expect(open, 1, reason: 'set-up: the popup');
          expect(seen, said);
          expect(words, credit > 0);
          expect(
            server.tripBodies.single['cardHoldShown']['amountMinor'],
            credit > 0 ? 0 : greaterThan(rise),
          );
        });
      });
    }

    testWidgets('credit covers a part: the hold is still said', (tester) async {
      await _onPhone(TargetPlatform.iOS, () async {
        await toSetPickup(tester, credit: 10);
        final said = reserve.evaluate().length;
        await close(tester);
        expect(said, 1);
      });
    });
  });

  group('row 6: the card is gone or too old', () {
    test('expired: not offered, also when it was the last choice', () async {
      final now = DateTime.now();
      final old = SavedCard(
        id: 'pm_old',
        brand: 'visa',
        last4: '1111',
        expMonth: 1,
        expYear: now.year - 1,
        holder: '',
      );
      final selection = RideSelectionController(
        currency: 'EUR',
        flags: FeatureFlags(),
        savedCards: SavedCardsController(
          store: MemorySavedCardsStore([old, ..._cards]),
        ),
      );
      addTearDown(selection.dispose);
      await selection.loadSavedCards();
      selection.setZonePaymentMethods(_zone);
      final brands = [for (final p in selection.payments()) p.brand];
      expect(brands, contains('card:pm_mc'));
      expect(brands, isNot(contains('card:pm_old')));
      selection.selectPaymentByBrand('card:pm_old');
      expect(selection.selectedPaymentItem()?.brand, 'cash');
    });

    test('removed, then a payment change to it: said in words, the ride '
        'keeps its method', () async {
      final api = ApiClient(
        env: _staging,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'code': 'invalid_request',
              'message': 'm',
              'reason': 'card_not_found',
            }),
            400,
          ),
        ),
      );
      Object? error;
      try {
        await PaymentSwitchController(
          api: api,
        ).switchTo(tripId: 'trp_1', brand: 'card:pm_gone');
      } catch (e) {
        error = e;
      }
      expect(
        (error! as PaymentSwitchException).message(L10n.current),
        L10n.current.paymentMethodNotAvailable,
      );
    });
  });

  // L-BOOK-CARD-GONE-WORDS (supervisor 2026-12-23 01:29): Book now and
  // Book later with a card that is no longer saved (removed on another
  // phone, 400 card_not_found): the payment-method box with its own words
  // opens, then the payment choice; never the general "could not book".
  group('L-BOOK-CARD-GONE-WORDS: a card no longer saved, at booking', () {
    for (final later in [false, true]) {
      final way = later ? 'Book later' : 'Book now';
      testWidgets('$way: its own words, then the payment choice', (
        tester,
      ) async {
        // Later rides offer cards only once that is switched on
        // (LaterRideMethods, off today): the proof is ready for that day.
        LaterRideMethods.debugAllOn = later;
        addTearDown(() => LaterRideMethods.debugAllOn = false);
        await _onPhone(TargetPlatform.iOS, () async {
          final (app, server) = await toSetPickup(
            tester,
            scheduledFor: later ? tomorrow() : null,
            refuse: 'card_not_found',
          );
          await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
          await settle(tester, 30);
          expect(server.tripBodies, hasLength(1), reason: 'one booking');
          expect(
            server.tripBodies.single['kind'],
            later ? 'scheduled' : isNot('scheduled'),
          );
          final box = find.byKey(const ValueKey('payment-method-refused'));
          expect(box, findsOneWidget, reason: '$way: the payment box');
          expect(
            find.descendant(
              of: box,
              matching: find.text(L10n.current.paymentCardRemoved),
            ),
            findsOneWidget,
          );
          expect(
            find.text(L10n.current.paymentMethodNotAvailable),
            findsNothing,
          );
          await tester.tap(find.text(L10n.current.gotIt));
          await settle(tester, 30);
          expect(
            find.byKey(const ValueKey('payment-screen-close')),
            findsOneWidget,
            reason: '$way: the payment choice opens',
          );
          expect(
            app.selection.selectedPaymentItem()?.brand,
            isNot('cash'),
            reason: 'Pay in car is not chosen for the rider',
          );
          await close(tester);
        });
      });
    }
  });
}
