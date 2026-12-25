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
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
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
import '../ride_selection/real_fonts.dart';

const _pickup = LatLng(48.8566, 2.3522);
const _dropoff = LatLng(49.3106, 2.3522);
const first = 7930; // 79,30 €
const drop = 7920; // 79,20 €
const rise = 8150; // 81,50 €
const cent = 7931; // 79,31 € (+1 cent)

/// movera-server stand-in. Every quote costs [price] (EUR) and lives [ttl].
class _Server {
  int price = first;

  /// L-LATER-DOUBLE (server #483): a booking without anotherCar is the same
  /// later ride as one booked minutes ago: 200 with that ride, not 201.
  bool sameBooked = false;

  /// L-LATER-POPUP-HOLD: quotes carry the server's card hold (115 %).
  bool holds = false;
  Duration ttl = const Duration(minutes: 5);
  final List<Map<String, dynamic>> quoteBodies = [];
  final List<Map<String, dynamic>> tripBodies = [];
  final Map<String, int> _totals = {};
  // One count for the file: a booked quote's id is never used again.
  static int _n = 0;

  final List<Map<String, dynamic>> rescheduleBodies = [];

  /// The answers of POST /trips before it takes the ride: 402s of the card.
  final List<String> refusals = [];

  /// The bank checks and the wallet sheets the rider saw.
  final List<String> checks = [];
  final List<Money> sheets = [];
  CardActionResult check = const CardActionSucceeded();

  /// The booked ride being changed, as the server has it now.
  Map<String, dynamic> booked = _booked('card');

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
                'categoryId': category,
                'total': {'amountMinor': total, 'currency': 'EUR'},
                'fareLines': <Object>[],
                if (holds)
                  'cardHold': {
                    'amount': {
                      'amountMinor': (total * 115 + 99) ~/ 100,
                      'currency': 'EUR',
                    },
                  },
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
      if (refusals.isNotEmpty) {
        final reason = refusals.removeAt(0);
        return _json({
          'code': 'conflict',
          'message': 'm',
          'reason': reason,
          if (reason == 'payment_action_required')
            'details': ['paymentIntentId:pi_check1'],
        }, 402);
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
        // The held card's own id, also after a bank check (rideCard.ts).
        'paymentMethodId': switch (body['paymentMethodId']) {
          'pi_check1' => 'demo-visa-4242',
          final id => id,
        },
      }, sameBooked && body['anotherCar'] != true ? 200 : 201);
    }
    if (request.method == 'POST' && path.endsWith('/reschedule')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      rescheduleBodies.add(body);
      // The real one keeps the ride's own payment method (service.ts:593).
      return _json({
        ...booked,
        'version': 5,
        'fare': {'amountMinor': _totals[body['quoteId']], 'currency': 'EUR'},
      });
    }
    if (request.method == 'GET' && path == '/api/v1/trips/trp_9') {
      return _json(booked);
    }
    if (request.method == 'GET' && path == '/api/v1/rider/trips') {
      return _json({
        'items': [booked],
      });
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static Map<String, dynamic> _booked(String method) => {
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

class _Booking extends BookingController {
  _Booking(BookingRepository store, this._server) : super(store: store);
  final _Server _server;

  @override
  CardActionConfirmer get cardActionConfirmer => _Confirmer(_server);

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        _server.sheets.add(amount);
        final n = _server.sheets.length;
        return (
          paymentMethodId: n == 1 ? 'pm_sheet' : 'pm_sheet$n',
          cancelled: false,
        );
      };
}

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this._server);
  final _Server _server;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    _server.checks.add(paymentIntentId);
    return _server.check;
  }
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
    BookingRepository(coordinator: BookingCoordinator(api: api)),
    server,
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
          initialPaymentMethod: editingReservationId == null
              ? null
              : res.byId(editingReservationId)?.paymentBrand,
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

/// A ride on the app's stand-in server, paid in the car.
Future<String> bookOnServer() async {
  final api = AppScope.instance.api;
  final quoted = await api.post(
    '/api/v1/quotes',
    body: <String, dynamic>{
      'rideType': 'economy',
      'pickup': <String, dynamic>{'lat': 59.3, 'lng': 18.0},
      'destination': <String, dynamic>{'lat': 59.4, 'lng': 18.1},
    },
  );
  final quote = Map<String, dynamic>.from(quoted['quote'] as Map);
  final created = await api.post(
    '/api/v1/rides',
    body: <String, dynamic>{
      'categoryId': 'economy',
      'paymentMethod': 'cash',
      'pickupAddress': 'A',
      'destinationAddress': 'B',
      'pickupLat': 59.3,
      'pickupLng': 18.0,
      'destinationLat': 59.4,
      'destinationLng': 18.1,
      'quoteId': quote['id'],
      'quoteSignedPayload': quote['signedPayload'],
      'quoteExpiresAt': quote['expiresAt'],
      'quoteTotalMinor': quote['totalMinor'],
      'fare': <String, dynamic>{
        'amountMinor': quote['totalMinor'],
        'currency': quote['currency'],
      },
    },
  );
  return (created['ride'] as Map)['id'] as String;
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

  tearDown(() {
    LaterRideMethods.debugAllOn = false;
    LaterRideMethods.debugOpened = false;
  });

  Future<(_App, _Server)> later(
    WidgetTester tester,
    String brand, {
    void Function(_Server server)? before,
  }) async {
    // The finished booking of a card, Apple Pay and Google Pay, as if the
    // owner had opened it.
    LaterRideMethods.debugOpened = true;
    final server = _Server();
    before?.call(server);
    final app = await _pumpSelect(tester, server, scheduledFor: tomorrow());
    await _pay(tester, app, brand);
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await settle(tester, 30);
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await settle(tester, 15);
    return (app, server);
  }

  // L-LATER-POPUP-HOLD: on the real Book later screens, with a card and
  // Movera credit, a higher price asks with the hold of the part the card
  // pays (ceil((81,50 - 50,00) x 115 %) = 36,23 €), not the full hold
  // (93,73 €), as Book now and the line above Confirm say it.
  for (final (credit, hold) in [(0.0, 9373), (50.0, 3623)]) {
    testWidgets('Book later, card, credit $credit: the price-rise popup '
        'asks with a hold of $hold', (tester) async {
      LaterRideMethods.debugAllOn = true;
      final server = _Server()..holds = true;
      final app = await _pumpSelect(tester, server, scheduledFor: tomorrow());
      await _pay(tester, app, 'card:demo-visa-4242');
      app.selection
        ..useWalletFirst = credit > 0
        ..setWalletBalance(credit);
      server.price = rise;
      await settle(tester, 3);
      await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
      await settle(tester, 30);
      await tester.tap(find.text(L10n.current.confirmAndSchedule));
      await settle(tester, 15);
      final shown = find.descendant(
        of: find.byKey(const ValueKey('select-ride-price-updated')),
        matching: find.byKey(const ValueKey('card-hold-shown')),
      );
      expect(shown, findsOneWidget, reason: 'the popup names the hold');
      expect(
        tester.widget<Text>(shown).data,
        CardHoldNotice.textFor(L10n.current, Money(hold, 'EUR')),
      );
      await close(tester);
    });
  }

  // L-LATER-DOUBLE (contract 0.18.247 bookLater.sameBooked): the same later
  // ride again within 2 minutes is answered 200 with the ride already
  // booked. The rider sees the contract's line in the price popup's frame;
  // "Book one more car" books exactly one more with anotherCar: true;
  // "View booked ride" opens that ride and books nothing.
  Future<_Server> sameAgain(WidgetTester tester) async {
    LaterRideMethods.debugAllOn = true;
    // The app language of the run, for the line too (as in the app).
    L10n.use(testLang);
    addTearDown(() => L10n.use('en'));
    // Pictures (OUT given): the real fonts, as the app draws them.
    if (shotDir.isNotEmpty) await tester.runAsync(loadRealFonts);
    final server = _Server()..sameBooked = true;
    final app = await _pumpSelect(tester, server, scheduledFor: tomorrow());
    await _pay(tester, app, 'cash');
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await settle(tester, 30);
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await settle(tester, 15);
    return server;
  }

  final sameDialog = find.byKey(const ValueKey('later-same-booked'));

  testWidgets('the same later ride again: the line and two buttons', (
    tester,
  ) async {
    final server = await sameAgain(tester);
    expect(server.tripBodies, hasLength(1));
    expect(server.tripBodies.single.containsKey('anotherCar'), isFalse);
    expect(sameDialog, findsOneWidget);
    final line = tester.widget<Text>(
      find.byKey(const ValueKey('later-same-booked-line')),
    );
    final lead = L10n.current.laterSameBookedLine('@', '@').split('@').first;
    expect(line.data, startsWith(lead));
    expect(line.data, isNot(L10n.current.laterSameBookedLineNoTime));
    expect(find.text(L10n.current.laterSameBookedView), findsOneWidget);
    expect(find.text(L10n.current.laterSameBookedOneMore), findsOneWidget);
    expect(find.text(L10n.current.laterSameBookedOneMoreNote), findsOneWidget);
    await shot(tester, 'later-same-booked');
    await close(tester);
  });

  // Later cards, gap 1 (2026-12-24): a pm_ of the wallet sheet is used once.
  testWidgets('Book one more car with Apple Pay: the second car has its own '
      'sheet and its own payment method', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final (_, server) = await later(
        tester,
        'apple',
        before: (s) => s.sameBooked = true,
      );
      expect(server.sheets, hasLength(1));
      await tester.tap(
        find.byKey(const ValueKey('later-same-booked-one-more')),
      );
      await settle(tester, 30);
      await close(tester);
      expect(server.sheets, hasLength(2));
      expect(server.tripBodies.map((b) => b['paymentMethodId']), [
        'pm_sheet',
        'pm_sheet2',
      ]);
      expect(server.tripBodies[1]['anotherCar'], isTrue);
    });
  });

  testWidgets('Book one more car: exactly one more, with anotherCar', (
    tester,
  ) async {
    final server = await sameAgain(tester);
    await tester.tap(find.byKey(const ValueKey('later-same-booked-one-more')));
    await settle(tester, 30);
    expect(server.tripBodies, hasLength(2));
    expect(server.tripBodies[1]['anotherCar'], isTrue);
    expect(
      server.tripBodies[1]['quoteId'],
      isNot(server.tripBodies[0]['quoteId']),
    );
    expect(sameDialog, findsNothing);
    await close(tester);
  });

  testWidgets('View booked ride: nothing more is booked', (tester) async {
    final server = await sameAgain(tester);
    await tester.tap(find.byKey(const ValueKey('later-same-booked-view')));
    await settle(tester, 30);
    expect(server.tripBodies, hasLength(1));
    expect(sameDialog, findsNothing);
    await close(tester);
  });

  testWidgets('the ✕: nothing more is booked', (tester) async {
    final server = await sameAgain(tester);
    await tester.tap(find.byKey(const ValueKey('later-same-booked-close')));
    await settle(tester, 15);
    expect(server.tripBodies, hasLength(1));
    expect(sameDialog, findsNothing);
    await close(tester);
  });

  // #911 supervisor NO: the guest's name stays on the second car and after
  // the ✕ (the booking flow is not over); only "View booked ride" ends it.
  group('a guest rides', () {
    setUp(() {
      GuestRiderDraft.instance
        ..clear()
        ..featureOn = true
        ..choose('Anna Berg');
    });
    tearDown(() {
      GuestRiderDraft.instance
        ..clear()
        ..featureOn = false;
    });

    testWidgets('Book one more car keeps the guest', (tester) async {
      final server = await sameAgain(tester);
      expect(server.tripBodies[0]['guestName'], 'Anna Berg');
      await tester.tap(
        find.byKey(const ValueKey('later-same-booked-one-more')),
      );
      await settle(tester, 30);
      expect(server.tripBodies, hasLength(2));
      expect(server.tripBodies[1]['anotherCar'], isTrue);
      expect(server.tripBodies[1]['guestName'], 'Anna Berg');
      await close(tester);
    });

    testWidgets('after the ✕ a new tap still books for the guest', (
      tester,
    ) async {
      final server = await sameAgain(tester);
      await tester.tap(find.byKey(const ValueKey('later-same-booked-close')));
      await settle(tester, 15);
      expect(GuestRiderDraft.instance.name, 'Anna Berg');
      await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
      await settle(tester, 30);
      if (find.text(L10n.current.confirmAndSchedule).evaluate().isNotEmpty) {
        await tester.tap(find.text(L10n.current.confirmAndSchedule));
        await settle(tester, 15);
      }
      expect(server.tripBodies, hasLength(2));
      expect(server.tripBodies[1]['guestName'], 'Anna Berg');
      await close(tester);
    });

    testWidgets('View booked ride ends it: the guest is forgotten', (
      tester,
    ) async {
      await sameAgain(tester);
      await tester.tap(find.byKey(const ValueKey('later-same-booked-view')));
      await settle(tester, 30);
      expect(GuestRiderDraft.instance.name, isNull);
      await close(tester);
    });
  });

  for (final (brand, method, id, platform, shown) in [
    ('cash', 'cash', null, TargetPlatform.iOS, 'Cash'),
    (
      'card:demo-visa-4242',
      'card',
      'demo-visa-4242',
      TargetPlatform.iOS,
      'Visa •••• 4242',
    ),
    ('card:pm_mc', 'card', 'pm_mc', TargetPlatform.iOS, 'Mastercard •••• 4444'),
    ('apple', 'apple_pay', 'pm_sheet', TargetPlatform.iOS, 'Apple Pay'),
    (
      'google_pay',
      'google_pay',
      'pm_sheet',
      TargetPlatform.android,
      'Google Pay',
    ),
  ]) {
    testWidgets('book for later with $brand: the method and its id', (
      tester,
    ) async {
      await _onPhone(platform, () async {
        final (app, server) = await later(tester, brand);
        expect(find.text(L10n.current.confirmAndSchedule), findsNothing);
        await settle(tester, 45);
        await close(tester);
        final body = server.tripBodies.single;
        expect(body['kind'], 'scheduled');
        expect(body['paymentMethod'], method);
        expect(body['paymentMethodId'], id);
        expect(server.sheets, hasLength(id == 'pm_sheet' ? 1 : 0));
        expect(app.reservations.all.single.paymentMethod, shown);
        expect(app.reservations.all.single.paymentBrand, brand);
      });
    });
  }

  String row(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('select-ride-pay-name')))
      .data!;

  for (final (brand, name, platform) in [
    ('card:demo-visa-4242', 'Visa •••• 4242', TargetPlatform.iOS),
    ('apple', 'Apple Pay', TargetPlatform.iOS),
    ('google_pay', 'Google Pay', TargetPlatform.android),
  ]) {
    testWidgets('later offers only Pay in car: $name is chosen for now, the '
        'row says Pay in car before Confirm and that is what is booked; back '
        'to now it is $name again', (tester) async {
      await _onPhone(platform, () async {
        final server = _Server();
        final app = await _pumpSelect(tester, server);
        await _pay(tester, app, brand);
        expect(row(tester), name);
        List<String> brands() =>
            app.selection.payments().map((p) => p.brand).toList();
        expect(brands(), containsAll(['cash', brand]));

        // As the screen's own time choice: the time, then a rebuild.
        void when(DateTime? at) {
          app.selection.scheduleFor(at);
          tester.element(find.byType(SelectRide)).markNeedsBuild();
        }

        when(tomorrow());
        await settle(tester, 10);
        expect(brands(), ['cash']);
        expect(row(tester), L10n.current.payCash);

        when(null);
        await settle(tester, 10);
        expect(row(tester), name);
        expect(app.selection.selectedPaymentItem()?.brand, brand);

        // Later once more, and booked.
        when(tomorrow());
        await settle(tester, 10);
        // The first tap prices the list for the new time (the screen's own
        // time choice does that at once), the second one books.
        await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
        await settle(tester, 80);
        await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
        await settle(tester, 30);
        expect(find.text(L10n.current.confirmAndSchedule), findsOneWidget);
        expect(find.text(L10n.current.payCash), findsWidgets);
        expect(find.textContaining(name), findsNothing);
        await tester.tap(find.text(L10n.current.confirmAndSchedule));
        await settle(tester, 60);
        await close(tester);
        expect(server.tripBodies.single['kind'], 'scheduled');
        expect(server.tripBodies.single['paymentMethod'], 'cash');
        expect(server.tripBodies.single['paymentMethodId'], isNull);
        expect(app.reservations.all.single.paymentBrand, 'cash');
        expect(
          L10n.isCashLabel(app.reservations.all.single.paymentMethod),
          isTrue,
        );
      });
    });
  }

  testWidgets('a method the rider chooses while later wins over the one of '
      'now', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final app = await _pumpSelect(tester, _Server());
      await _pay(tester, app, 'card:demo-visa-4242');
      app.selection.scheduleFor(tomorrow());
      app.selection.selectPayment(0);
      app.selection.scheduleFor(null);
      expect(app.selection.selectedPaymentItem()?.brand, 'cash');
      await close(tester);
    });
  });

  testWidgets('a booked ride paid by card shows its card when it is changed; '
      'nothing else is offered but Pay in car', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final server = _Server();
      final reservations = ReservationController(
        store: ApiReservationRepository(
          api: ApiClient(client: server.client, env: _staging),
          cardName: (_) => 'Visa •••• 4242',
        ),
      );
      await tester.runAsync(reservations.hydrate);
      final app = await _pumpSelect(
        tester,
        server,
        scheduledFor: tomorrow().add(const Duration(hours: 1)),
        reservations: reservations,
        editingReservationId: 'trp_9',
        pickupConfirmed: true,
      );
      app.selection.setZonePaymentMethods(_zone);
      await settle(tester, 5);
      expect(
        app.selection.payments().map((p) => p.brand),
        unorderedEquals(['cash', 'card:demo-visa-4242']),
      );
      expect(row(tester), 'Visa •••• 4242');
      await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
      await settle(tester, 30);
      await tester.tap(find.text(L10n.current.resConfirmChanges));
      await settle(tester, 60);
      await close(tester);
      expect(server.rescheduleBodies, hasLength(1));
      expect(reservations.byId('trp_9')!.paymentMethod, 'Visa •••• 4242');
    });
  });

  testWidgets('the bank wants a check: checked, sent once more with the '
      'checked hold, booked once', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final (app, server) = await later(
        tester,
        'card:demo-visa-4242',
        before: (s) => s.refusals.add('payment_action_required'),
      );
      await settle(tester, 45);
      await close(tester);
      expect(server.checks, ['pi_check1']);
      expect(server.tripBodies.map((b) => b['paymentMethodId']), [
        'demo-visa-4242',
        'pi_check1',
      ]);
      expect(server.tripBodies.map((b) => b['paymentMethod']).toSet(), {
        'card',
      });
      expect(app.reservations.all.single.paymentMethod, 'Visa •••• 4242');
      expect(app.reservations.all.single.paymentBrand, 'card:demo-visa-4242');
    });
  });

  testWidgets('a second check after the repeat is a decline: no endless '
      'loop, nothing booked', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final (app, server) = await later(
        tester,
        'card:demo-visa-4242',
        before: (s) => s.refusals.addAll([
          'payment_action_required',
          'payment_action_required',
        ]),
      );
      await settle(tester, 30);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('declined-close')));
      await settle(tester, 20);
      expect(find.text(L10n.current.ctaSchedule('Movera')), findsOneWidget);
      await close(tester);
      expect(server.checks, hasLength(1));
      expect(server.tripBodies, hasLength(2));
      expect(app.reservations.all, isEmpty);
    });
  });

  testWidgets('the card is declined: said so, nothing booked, the choice '
      'stays', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final (app, server) = await later(
        tester,
        'card:demo-visa-4242',
        before: (s) => s.refusals.add('payment_declined'),
      );
      await settle(tester, 10);
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(find.textContaining('Visa •••• 4242'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('declined-close')));
      await settle(tester, 20);
      expect(app.selection.selectedPaymentItem()?.brand, 'card:demo-visa-4242');
      await close(tester);
      expect(server.tripBodies, hasLength(1));
      expect(app.reservations.all, isEmpty);
    });
  });

  group('the payment fields', () {
    test('every method with its id', () {
      expect(tripPaymentFields(brand: 'card:pm_1'), {
        'paymentMethod': 'card',
        'paymentMethodId': 'pm_1',
      });
      expect(tripPaymentFields(brand: 'card:pm_1', cardCheck: 'pi_1'), {
        'paymentMethod': 'card',
        'paymentMethodId': 'pi_1',
      });
      expect(tripPaymentFields(brand: 'apple', methodId: 'pm_a'), {
        'paymentMethod': 'apple_pay',
        'paymentMethodId': 'pm_a',
      });
      expect(tripPaymentFields(brand: 'google_pay', methodId: 'pm_g'), {
        'paymentMethod': 'google_pay',
        'paymentMethodId': 'pm_g',
      });
      // Klarna, Revolut Pay and Link carry no id, also on a repeat.
      for (final app in ['klarna', 'revolut_pay', 'link']) {
        expect(
          tripPaymentFields(brand: app, methodId: 'pm_k', cardCheck: 'pi_1'),
          {'paymentMethod': app},
        );
      }
      expect(tripPaymentFields(brand: 'cash'), {'paymentMethod': 'cash'});
      expect(tripPaymentFields(brand: 'wallet'), {'paymentMethod': 'cash'});
    });

    // Control: what a ride NOW sends, first and as a repeat after the bank's
    // check, is what main sent (c2be713c booking_coordinator.dart:331-343).
    for (final (brand, method, id, repeat) in [
      ('cash', 'cash', null, null),
      ('card:pm_1', 'card', 'pm_1', 'pi_1'),
      ('apple', 'apple_pay', 'pm_s', 'pi_1'),
      ('google_pay', 'google_pay', 'pm_s', 'pi_1'),
      ('klarna', 'klarna', null, null),
      ('revolut_pay', 'revolut_pay', null, null),
      ('link', 'link', null, null),
    ]) {
      test('control, ride now with $brand, first and repeat', () {
        Map<String, dynamic> body(String? cardCheck) =>
            BookingCoordinator.contractTripBody(
              quoteId: 'qte_x',
              categoryId: 'economy',
              paymentMethod: brand,
              cardCheck: cardCheck,
              walletPaymentMethodId: 'pm_s',
              pickupLat: 59.3,
              pickupLng: 18,
              destinationLat: 59.4,
              destinationLng: 18.1,
            );
        for (final (sent, expected) in [
          (body(null), id),
          (body('pi_1'), repeat),
        ]) {
          expect(sent['paymentMethod'], method);
          expect(sent.containsKey('paymentMethodId'), expected != null);
          expect(sent['paymentMethodId'], expected);
        }
      });
    }

    for (final brand in [null, '', 'visa', 'card:', 'Visa •••• 4242']) {
      test('"$brand" is refused, never sent as cash', () {
        expect(
          () => tripPaymentFields(brand: brand),
          throwsA(isA<UnknownPaymentMethodException>()),
        );
      });
    }
  });

  ReservationDraft draft(String name, {String? brand}) => ReservationDraft(
    scheduledPickupAt: tomorrow(),
    pickup: const ReservationPlace(label: 'A', lat: 48.8566, lng: 2.3522),
    destination: const ReservationPlace(label: 'B', lat: 49.3106, lng: 2.3522),
    categoryId: 'economy',
    categoryName: 'Movera',
    categoryImage: '',
    price: first / 100,
    currency: 'EUR',
    paymentMethod: name,
    paymentBrand: brand,
  );

  test('a booking that does not know its method stops: nothing is asked or '
      'booked, and the rider is told', () async {
    final server = _Server();
    final repository = ApiReservationRepository(
      api: ApiClient(client: server.client, env: _staging),
    );
    Object? error;
    try {
      await repository.createReservation(draft('Visa •••• 4242'));
    } catch (e) {
      error = e;
    }
    expect(error, isA<UnknownPaymentMethodException>());
    expect(server.quoteBodies, isEmpty);
    expect(server.tripBodies, isEmpty);
    expect(
      reservationErrorMessage(error!, ReservationAction.book),
      L10n.current.resErrBookUnknown,
    );
  });

  // RULE MONEY (contract 0.18.279 cardPayments.laterRides): a release opens
  // nothing. Only the owner opens it.
  const three = ['cards', 'card:demo-visa-4242', 'apple', 'google_pay'];

  test('as the app is released, with nothing set: a later ride offers Pay in '
      'car and no card, Apple Pay or Google Pay', () {
    expect(LaterRideMethods.offers('cash'), isTrue);
    for (final brand in [...three, 'klarna', 'revolut_pay', 'link']) {
      expect(LaterRideMethods.offers(brand), isFalse, reason: brand);
    }
  });

  test('opened: the saved cards, Apple Pay and Google Pay; Klarna, Revolut '
      'Pay and Link stay closed', () {
    LaterRideMethods.debugOpened = true;
    for (final brand in ['cash', ...three]) {
      expect(LaterRideMethods.offers(brand), isTrue, reason: brand);
    }
    for (final brand in ['klarna', 'revolut_pay', 'link']) {
      expect(LaterRideMethods.offers(brand), isFalse, reason: brand);
    }
  });

  for (final opened in [false, true]) {
    testWidgets(
      'Choose a ride for later, ${opened ? 'opened: lists the cards '
                'and Apple Pay' : 'as released: lists only Pay in car'}',
      (tester) async {
        LaterRideMethods.debugOpened = opened;
        await _onPhone(TargetPlatform.iOS, () async {
          final app = await _pumpSelect(
            tester,
            _Server(),
            scheduledFor: tomorrow(),
          );
          app.selection.setZonePaymentMethods(_zone);
          app.selection.setPlatformPayReady(true);
          await settle(tester, 3);
          final brands = app.selection.payments().map((p) => p.brand);
          expect(brands, contains('cash'));
          for (final brand in ['card:demo-visa-4242', 'card:pm_mc', 'apple']) {
            expect(brands.contains(brand), opened, reason: brand);
          }
          await close(tester);
        });
      },
    );
  }

  for (final brand in ['card:demo-visa-4242', 'apple', 'google_pay']) {
    test('a draft with $brand that comes past the list is refused: nothing '
        'is asked or booked', () async {
      final server = _Server();
      final repository = ApiReservationRepository(
        api: ApiClient(client: server.client, env: _staging),
      );
      await expectLater(
        repository.createReservation(draft('Visa •••• 4242', brand: brand)),
        throwsA(isA<UnknownPaymentMethodException>()),
      );
      expect(server.quoteBodies, isEmpty);
      expect(server.tripBodies, isEmpty);
    });
  }

  testWidgets('a zone without Pay in car: for later the rider reads that no '
      'method is available, and nothing is sent', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      final server = _Server();
      final app = await _pumpSelect(tester, server, scheduledFor: tomorrow());
      app.selection.setZonePaymentMethods(const ['card']);
      tester.element(find.byType(SelectRide)).markNeedsBuild();
      await settle(tester, 5);
      expect(app.selection.payments(), isEmpty);
      await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
      await settle(tester, 20);
      final confirm = find.text(L10n.current.confirmAndSchedule);
      if (confirm.evaluate().isNotEmpty) {
        await tester.tap(confirm);
        await settle(tester, 20);
      }
      // The row still reads "Pay in car" (the screen's stand-in when nothing
      // is offered, as on main); the words come after Confirm.
      expect(find.text(L10n.current.noPaymentMethod), findsWidgets);
      expect(server.tripBodies, isEmpty);
      expect(app.reservations.all, isEmpty);
      await close(tester);
    });
  });

  test('the ride shows the SERVER\'s method, not the one asked for', () {
    final trip = {..._Server._booked('cash')}..remove('paymentMethodId');
    final kept = ApiReservationRepository.reservationOfTrip(
      trip,
      draft: draft('Visa •••• 4242', brand: 'card:demo-visa-4242'),
    );
    expect(kept.paymentBrand, 'cash');
    expect(L10n.isCashLabel(kept.paymentMethod), isTrue);
    final card = ApiReservationRepository.reservationOfTrip(
      _Server._booked('card'),
      cardName: (brand) =>
          brand == 'card:demo-visa-4242' ? 'Visa •••• 4242' : null,
    );
    expect(card.paymentMethod, 'Visa •••• 4242');
    expect(card.paymentBrand, 'card:demo-visa-4242');
  });

  for (final (brand, method, id) in [
    ('cash', 'cash', null),
    ('card:demo-visa-4242', 'card', 'demo-visa-4242'),
  ]) {
    testWidgets('control, book now with $brand', (tester) async {
      await _onPhone(TargetPlatform.iOS, () async {
        final server = _Server();
        final app = await _pumpSelect(tester, server);
        await _pay(tester, app, brand);
        await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
        await settle(tester, 30);
        await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
        await settle(tester, 30);
        final body = server.tripBodies.first;
        await close(tester);
        expect(body['kind'], 'live');
        expect(body['paymentMethod'], method);
        expect(body['paymentMethodId'], id);
      });
    });
  }

  testWidgets('changing a booked ride (every method on): another card is '
      'saved at once by the payment switch, not by the other changes', (
    tester,
  ) async {
    LaterRideMethods.debugAllOn = true;
    await _onPhone(TargetPlatform.iOS, () async {
      final server = _Server()..booked = _Server._booked('cash');
      server.booked.remove('paymentMethodId');
      // The app's own stand-in server takes the switch of this ride.
      final id = (await tester.runAsync(bookOnServer))!;
      server.booked['tripId'] = id;
      Future<Map<String, dynamic>> onServer() async => tripProjectionOf(
        await AppScope.instance.api.get(AppScope.instance.api.tripPath(id)),
      )!;
      final api = ApiClient(client: server.client, env: _staging);
      final reservations = ReservationController(
        store: ApiReservationRepository(
          api: api,
          cardName: (brand) =>
              AppScope.instance.savedCards.byMethodBrand(brand)?.displayName,
        ),
      );
      await tester.runAsync(reservations.hydrate);
      final app = await _pumpSelect(
        tester,
        server,
        scheduledFor: tomorrow().add(const Duration(hours: 1)),
        reservations: reservations,
        editingReservationId: id,
        pickupConfirmed: true,
      );
      app.selection.setZonePaymentMethods(_zone);
      await settle(tester, 3);
      expect(app.selection.selectedPaymentItem()?.brand, 'cash');
      Future<void> live([int n = 20]) async {
        for (var i = 0; i < n; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
      await live();
      await tester.tap(
        find.byKey(const ValueKey('payment-row-card:demo-visa-4242')),
      );
      await tester.pump();
      // What the server answers when the list is read again.
      server.booked = {..._Server._booked('card'), 'tripId': id, 'version': 4};
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await live();
      final trip = (await tester.runAsync(onServer))!;
      expect(trip['paymentMethod'], 'card');
      expect(trip['paymentMethodId'], 'demo-visa-4242');
      expect(app.selection.selectedPaymentItem()?.brand, 'card:demo-visa-4242');
      expect(reservations.byId(id)!.paymentMethod, 'Visa •••• 4242');
      expect(server.rescheduleBodies, isEmpty);
      await close(tester);
    });
  });

  test('the other changes keep the ride\'s method and never name another '
      'one', () async {
    final server = _Server();
    final repository = ApiReservationRepository(
      api: ApiClient(client: server.client, env: _staging),
    );
    await repository.hydrate();
    final next = await repository.updateReservation(
      'trp_9',
      const ReservationPatch(paymentMethod: 'Cash', price: first / 100),
    );
    expect(server.quoteBodies.single['paymentMethod'], 'card');
    expect(
      server.rescheduleBodies.single.keys,
      isNot(contains('paymentMethod')),
    );
    expect(next.paymentBrand, 'card:demo-visa-4242');
  });
}
