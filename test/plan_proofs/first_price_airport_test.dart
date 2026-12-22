import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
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

  /// True: the terminal is still offered (until the price is on screen).
  bool terminalOpen = false;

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
      if (!terminalOpen && (body['dropoff'] as Map)['airportPointId'] != null) {
        return _json({
          'code': 'invalid_request',
          'message': 'This airport pickup point is not available.',
          'reason': 'airport_point_invalid',
        }, 400);
      }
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
      if (!terminalOpen && (body['dropoff'] as Map)['airportPointId'] != null) {
        return _json({
          'code': 'invalid_request',
          'message': 'This airport pickup point is not available.',
          'reason': 'airport_point_invalid',
        }, 400);
      }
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
  final booking = BookingController(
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

/// Ledger J23c (worker 5, 2026-12-22): Choose a ride asks the first price
/// for a terminal the server does not take any more.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
    AirportPlaceMemory.clear();
  });

  testWidgets('the first price: "Choose your terminal" is said, and the next '
      'try has its prices', (tester) async {
    await _onPhone(TargetPlatform.iOS, () async {
      AirportPlaceMemory.remember(
        AirportPoint(
          pointId: 'cdg_t2f',
          label: 'Terminal 2F',
          at: GeoPoint(_dropoff.latitude, _dropoff.longitude),
        ),
      );
      final server = _Server();
      await _pumpSelect(tester, server);
      expect(
        (server.quoteBodies.first['dropoff'] as Map)['airportPointId'],
        'cdg_t2f',
        reason: 'set-up',
      );
      final said = find
          .text(L10n.current.airportChooseTerminal)
          .evaluate()
          .length;
      await close(tester);
      expect(said, 1);
      expect(server.quoteBodies, hasLength(1));

      // She goes on with the same place.
      final again = _Server();
      final app = await _pumpSelect(tester, again);
      final price = app.selection.authoritativeQuotes['economy'];
      await close(tester);
      expect(price, isNotNull);
    });
  });

  // The terminal is taken away between the price and the booking
  // (movera-server trips/service.ts:182 and quotes/service.ts:154).
  for (final later in [false, true]) {
    testWidgets('${later ? 'a ride for later' : 'a ride now'}: gone after the '
        'price: "Choose your terminal", nothing booked, not "could not book"; '
        'the next price goes without it', (tester) async {
      await _onPhone(TargetPlatform.iOS, () async {
        AirportPlaceMemory.remember(
          AirportPoint(
            pointId: 'cdg_t2f',
            label: 'Terminal 2F',
            at: GeoPoint(_dropoff.latitude, _dropoff.longitude),
          ),
        );
        final server = _Server()..terminalOpen = true;
        final app = await _pumpSelect(
          tester,
          server,
          scheduledFor: later ? tomorrow() : null,
        );
        app.selection.selectPaymentByBrand('cash');
        tester.element(find.byType(SelectRide)).markNeedsBuild();
        await settle(tester, 5);
        List<String> texts() => [
          for (final e in find.byType(Text).evaluate())
            ?((e.widget as Text).data ??
                (e.widget as Text).textSpan?.toPlainText()),
        ];
        debugPrint('AIR choose ($later): ${texts()}');
        await tester.tap(
          find.text(
            later
                ? L10n.current.ctaSchedule('Movera')
                : L10n.current.ctaSelect('Movera'),
          ),
        );
        await settle(tester, 30);
        final confirm = find.byKey(const ValueKey('set-pickup-confirm'));
        expect(confirm, findsOneWidget, reason: 'set-up');
        server.terminalOpen = false;
        final asked = server.quoteBodies.length;
        await tester.tap(confirm);
        final seen = <String>{};
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          seen.addAll(texts());
        }
        await close(tester);
        expect(
          server.quoteBodies.length + server.tripBodies.length,
          greaterThan(asked),
          reason: 'set-up: something was sent after Confirm',
        );
        expect(seen, contains(L10n.current.airportChooseTerminal));
        expect(seen, isNot(contains(L10n.current.bookingFailed)));
        expect(
          AirportPlaceMemory.pointIdAt(_dropoff.latitude, _dropoff.longitude),
          isNull,
        );
      });
    });
  }
}
