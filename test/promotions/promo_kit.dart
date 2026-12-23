// PROMOTIONS price (contract 0.18.213): shared set-up for the promotion
// price tests (not a test). A movera-server stand-in whose quotes carry the
// server's `appliedDiscount` while [PromoServer.promotion] is on, and the
// real Choose your ride screen on it.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

import '../price_updated/shots.dart';

/// The server's total for economy: the full price.
const promoFull = 25000;

/// What the promotion takes off.
const promoOff = 5000;

String kr(int minor) => formatMoney(Money(minor, 'SEK'));

/// The wire `appliedDiscount` of [promoOff] (20 %).
Map<String, Object?> promoAppliedDiscount([int off = promoOff]) => {
  'source': 'promotion',
  'id': 'prm_x',
  'amount': {'amountMinor': off, 'currency': 'SEK'},
  'percentOff': 20,
  'paidBy': 'movera',
};

/// The trip's Movera-paid discount fare line, as the server writes it.
Map<String, Object?> promoFareLine([int off = promoOff]) => {
  'code': 'discount',
  'amount': {'amountMinor': -off, 'currency': 'SEK'},
  'paidBy': 'movera',
  'source': {'type': 'promotion', 'id': 'prm_x'},
};

/// movera-server stand-in: every economy quote costs [promoFull] and lives
/// [ttl]; while [promotion] is on it carries the applied discount.
class PromoServer {
  bool promotion = true;
  Duration ttl = const Duration(minutes: 5);
  int quoteRounds = 0;
  int _n = 0;

  /// The first `POST /trips` answers 409 `discount_not_available` and the
  /// promotion is over from then on.
  bool refuseFirstTrip = false;
  final List<Map<String, dynamic>> tripBodies = [];
  final List<Map<String, dynamic>> refusedTripBodies = [];

  /// The server's rule today (movera-server src/promotions/wire.ts): a price
  /// asked for another method than pay in car has no discount, and a price
  /// with one is not booked with another method. Off: the discount fits
  /// every method.
  bool payInCarOnly = false;
  final List<Map<String, dynamic>> quoteBodies = [];
  bool _gives(Object? method) =>
      promotion && (!payInCarOnly || method == null || method == 'cash');

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      quoteRounds++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      quoteBodies.add(body);
      final gives = _gives(body['paymentMethod']);
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            {
              'quoteId': 'qte_${++_n}_${gives ? 'promo' : 'plain'}',
              'categoryId': category,
              'total': {
                'amountMinor': category == 'economy'
                    ? promoFull
                    : promoFull + 9000,
                'currency': 'SEK',
              },
              'fareLines': <Object>[],
              'expiresAt': DateTime.now().toUtc().add(ttl).toIso8601String(),
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
              'pickupAt': body['scheduledAt'],
              if (gives) 'appliedDiscount': promoAppliedDiscount(),
            },
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/v1/trips') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final wrongMethod =
          payInCarOnly &&
          '${body['quoteId']}'.endsWith('_promo') &&
          body['paymentMethod'] != 'cash';
      if (refuseFirstTrip || wrongMethod) {
        if (refuseFirstTrip) promotion = false;
        refuseFirstTrip = false;
        refusedTripBodies.add(body);
        return _json({
          'code': 'conflict',
          'message': 'The discount is no longer available.',
          'reason': 'discount_not_available',
        }, 409);
      }
      tripBodies.add(body);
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
        'fare': {'amountMinor': promoFull, 'currency': 'SEK'},
        // The discount is held at booking: the trip carries its line.
        'fareLines': [
          if ('${body['quoteId']}'.endsWith('_promo')) promoFareLine(),
        ],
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

/// Records each ride-now booking and stops there (Finding is not under
/// test): what was sent and the order.
class PromoBooking extends BookingController {
  final List<String?> quoteIds = [];
  final List<int?> totals = [];
  final List<double> prices = [];
  final List<bool> accepted = [];
  final List<String> methods = [];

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
    quoteIds.add(quoteId);
    totals.add(quoteTotalMinor);
    prices.add(price);
    accepted.add(priceAccepted);
    methods.add(paymentMethod);
    throw StateError('stop here');
  }
}

class PromoApp {
  PromoApp(this.selection, this.reservations, this.booking);
  final RideSelectionController selection;
  final ReservationController reservations;
  final PromoBooking booking;
}

Future<void> promoSettle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Real seconds pass (quote expiry is judged on the wall clock).
Future<void> promoWait(WidgetTester tester, int seconds) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(seconds: seconds)));
  await promoSettle(tester, 3);
}

/// The real Choose your ride screen on [server], in [testLang].
Future<PromoApp> pumpPromoSelect(
  WidgetTester tester,
  PromoServer server, {
  DateTime? scheduledFor,
  DefaultPaymentStore? paymentStore,
}) async {
  final api = ApiClient(
    client: server.client,
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    ),
  );
  final selection = RideSelectionController(
    catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
    quotes: ApiQuoteRepository(api: api),
    flags: FeatureFlags(),
    paymentStore: paymentStore,
  );
  addTearDown(selection.dispose);
  final reservations = ReservationController(
    store: ApiReservationRepository(api: api),
  );
  final booking = PromoBooking();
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
          reservations: reservations,
          booking: booking,
          initialScheduledFor: scheduledFor,
        ),
      ),
    ),
  );
  await promoSettle(tester, 15);
  return PromoApp(selection, reservations, booking);
}

Future<void> promoClose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}
