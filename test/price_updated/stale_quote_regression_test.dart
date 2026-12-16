// Stale quote at Confirm (Rules audits/impact/stale-quote-no-booking-
// 2026-11-28.md): the screen books a quote only with 10 s left, while the
// quote cache handed back any unexpired quote under 20 s old, so a Confirm
// with under 10 s left sent nothing and booked nothing. S1, S1b, S2, S3 are
// the proof's tests (they fail on rider main 446cb567); H3a/H3b cover a
// 409 quote_expired on POST /trips (Book for later): priced once more, a
// rise asks the v8 popup, a drop books. Real SelectRide + Set pickup, fake
// movera-server (POST /quotes, /trips), French, quotes living 15 s.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shots.dart';

const _pickup = LatLng(48.8566, 2.3522);
const _dropoff = LatLng(49.3106, 2.3522);
const first = 7930; // 79,30 €
const drop = 7920; // 79,20 €
const rise = 8150; // 81,50 €

/// movera-server stand-in. Every quote costs [price] (EUR) and lives [ttl].
class StaleServer {
  int price = first;
  Duration ttl = const Duration(minutes: 5);
  final List<Map<String, dynamic>> quoteBodies = [];
  final List<Map<String, dynamic>> tripBodies = [];
  final Map<String, int> _totals = {};
  int _n = 0;
  bool failQuotes = false;
  bool tripConflict = false;

  /// The price after the 409 quote_expired (the ride is priced again).
  int? priceAfterConflict;

  /// Quotes asked by the reservation repository at booking time (they
  /// carry the payment method), as opposed to list / pin quotes.
  int get bookingQuotes =>
      quoteBodies.where((b) => b.containsKey('paymentMethod')).length;

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      quoteBodies.add(body);
      if (failQuotes) throw http.ClientException('network down');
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
      tripBodies.add(body);
      if (tripConflict) {
        // movera-server src/trips/service.ts:85 (ApiError body: reason at
        // the top level).
        tripConflict = false;
        price = priceAfterConflict ?? price;
        return _json({
          'code': 'conflict',
          'message': 'This price expired. Ask for a new one.',
          'reason': 'quote_expired',
        }, 409);
      }
      return _json({
        'tripId': 'trp_${tripBodies.length}',
        'kind': 'scheduled',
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
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
}

/// Records the ride-now booking and stops there (Finding is not under test).
class StaleBooking extends BookingController {
  int submits = 0;
  double? price;
  int? quoteTotalMinor;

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
    submits++;
    this.price = price;
    this.quoteTotalMinor = quoteTotalMinor;
    throw StateError('stop here');
  }
}

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

final _dialog = find.byKey(const ValueKey('select-ride-price-updated'));
final _accept = find.byKey(const ValueKey('select-ride-price-accept'));

Future<void> settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Real seconds pass (quote expiry is judged on the wall clock).
Future<void> wait(WidgetTester tester, int seconds) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(seconds: seconds)));
  await settle(tester, 3);
}

String eur(int minor) => formatMoney(Money(minor, 'EUR'));

DateTime tomorrow() => StockholmSchedule.clampPickup(
  StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
);

class StaleApp {
  StaleApp(this.selection, this.reservations, this.booking);
  final RideSelectionController selection;
  final ReservationController reservations;
  final StaleBooking booking;
}

Future<StaleApp> pumpSelect(
  WidgetTester tester,
  StaleServer server, {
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
  );
  addTearDown(selection.dispose);
  final res =
      reservations ??
      ReservationController(store: ApiReservationRepository(api: api));
  final booking = StaleBooking();
  phone(tester);
  await tester.pumpWidget(
    framed(
      MaterialApp(
        locale: const Locale('fr'),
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
          editingReservationId: editingReservationId,
        ),
      ),
    ),
  );
  await settle(tester, 15);
  return StaleApp(selection, res, booking);
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// The v8 popup (as test/price_updated/price_updated_select_ride_test.dart):
/// only the new price, naming the ride.
void expectPopup(int was, int now) {
  expect(_dialog, findsOneWidget);
  Finder inDialog(Finder f) => find.descendant(of: _dialog, matching: f);
  expect(
    inDialog(find.text(L10n.current.priceRecalculatedTitle)),
    findsOneWidget,
  );
  expect(
    inDialog(find.text(L10n.current.bookCategoryForPrice('Movera', eur(now)))),
    findsOneWidget,
  );
  expect(inDialog(find.textContaining(eur(was))), findsNothing);
}

List<String> texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
    .where((x) => x.trim().isNotEmpty)
    .toList();

final _confirm = find.byKey(const ValueKey('set-pickup-confirm'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('fr');
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });

  // Quote lives 15 s. Set pickup opens; 6 s later (under 10 s left, the
  // batch under 20 s old) the rider confirms.
  Future<(StaleApp, StaleServer, int)> staleConfirm(WidgetTester tester) async {
    final server = StaleServer()..ttl = const Duration(seconds: 15);
    final app = await pumpSelect(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await settle(tester, 30);
    expect(_confirm, findsOneWidget);
    await wait(tester, 6);
    final quotesBefore = server.quoteBodies.length;
    await tester.tap(_confirm);
    await settle(tester, 40);
    return (app, server, quotesBefore);
  }

  testWidgets('S1 Book now, quote <10 s left, batch <20 s old: booked', (
    tester,
  ) async {
    final (app, server, _) = await staleConfirm(tester);
    await shot(tester, 's1-book-now-stale');
    expect(app.booking.submits, 1, reason: 'the rider confirmed a valid ride');
    expect(_dialog, findsNothing, reason: 'same price: no popup');
    expect(app.booking.quoteTotalMinor, first);
    await close(tester);
  });

  testWidgets('S1b Book now stale: one fresh POST /quotes, the fresh quote '
      'is booked', (tester) async {
    final (app, server, before) = await staleConfirm(tester);
    expect(
      server.quoteBodies.length - before,
      1,
      reason: 'the held quote failed the 10 s margin: asked anew',
    );
    expect(app.booking.submits, 1);
    expect(app.booking.quoteTotalMinor, first);
    await close(tester);
  });

  testWidgets('S1 control: 5 min quote, same timing -> booked', (tester) async {
    final server = StaleServer();
    final app = await pumpSelect(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await settle(tester, 30);
    await wait(tester, 6);
    final before = server.quoteBodies.length;
    await tester.tap(_confirm);
    await settle(tester, 40);
    expect(app.booking.submits, 1);
    expect(server.quoteBodies.length, before, reason: 'a good quote is kept');
    await close(tester);
  });

  testWidgets('S2 Schedule, quote <10 s left before Programmer: Set pickup '
      'opens', (tester) async {
    final server = StaleServer()..ttl = const Duration(seconds: 15);
    await pumpSelect(tester, server, scheduledFor: tomorrow());
    await wait(tester, 6);
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await settle(tester, 40);
    await shot(tester, 's2-schedule-stale-before-set-pickup');
    expect(find.text(L10n.current.confirmAndSchedule), findsOneWidget);
    await close(tester);
  });

  testWidgets('S3 Schedule, Confirmer et programmer at <10 s left: booked', (
    tester,
  ) async {
    final server = StaleServer()..ttl = const Duration(seconds: 15);
    final app = await pumpSelect(tester, server, scheduledFor: tomorrow());
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await settle(tester, 30);
    expect(find.text(L10n.current.confirmAndSchedule), findsOneWidget);
    await wait(tester, 6);
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await settle(tester, 40);
    await shot(tester, 's3-schedule-stale-confirm');
    expect(server.tripBodies, hasLength(1));
    expect(app.reservations.all, hasLength(1));
    await close(tester);
  });

  testWidgets('H1 re-quote network error: nothing booked', (tester) async {
    final server = StaleServer()..ttl = const Duration(seconds: 13);
    final app = await pumpSelect(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await settle(tester, 30);
    await wait(tester, 14);
    server.failQuotes = true;
    await tester.tap(_confirm);
    await settle(tester, 60);
    expect(app.booking.submits, 0);
    await close(tester);
  });

  testWidgets('H2 double tap Confirm: one booking', (tester) async {
    final server = StaleServer();
    final app = await pumpSelect(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await settle(tester, 30);
    await tester.tap(_confirm);
    await tester.pump(const Duration(milliseconds: 30));
    if (_confirm.evaluate().isNotEmpty) {
      await tester.tap(_confirm, warnIfMissed: false);
    }
    await settle(tester, 40);
    expect(app.booking.submits, 1);
    await close(tester);
  });

  Future<(StaleApp, StaleServer)> conflictSchedule(
    WidgetTester tester,
    int after,
  ) async {
    final server = StaleServer()
      ..tripConflict = true
      ..priceAfterConflict = after;
    final app = await pumpSelect(tester, server, scheduledFor: tomorrow());
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await settle(tester, 30);
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await settle(tester, 60);
    return (app, server);
  }

  testWidgets('H3a Schedule, POST /trips 409 quote_expired, price rose: '
      'v8 popup, yes books the new price', (tester) async {
    final (app, server) = await conflictSchedule(tester, rise);
    expectPopup(first, rise);
    await shot(tester, 'h3a-409-quote-expired-rise');
    await tester.tap(_accept);
    await settle(tester, 60);
    expect(server.tripBodies, hasLength(2));
    expect(server.tripBodies.last['priceAccepted'], isTrue);
    expect(app.reservations.all, hasLength(1));
    await close(tester);
  });

  testWidgets('H3b Schedule, POST /trips 409 quote_expired, price dropped: '
      'booked at the lower price, no popup', (tester) async {
    final (app, server) = await conflictSchedule(tester, drop);
    expect(_dialog, findsNothing);
    expect(server.tripBodies, hasLength(2));
    expect(server.tripBodies.last.containsKey('priceAccepted'), isFalse);
    expect(app.reservations.all, hasLength(1));
    await close(tester);
  });
}
