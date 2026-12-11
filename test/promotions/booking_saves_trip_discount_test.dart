// PROMOTIONS price (contract 0.18.213): once the trip exists, its discount
// is the trip's own. The booking saves the created trip's Movera-paid
// discount fare line with the ride (the fare stays the full fare), so the
// searching screen opens on what the rider pays. A created trip without the
// line saves none, whatever the quote said.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/application/trip_route_line.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'promo_kit.dart';

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _pickup = GeoPoint(59.3326, 18.0649);
const _dropoff = GeoPoint(59.3143, 18.0735);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

var _quotes = 0;

/// A new quote id each time: the app never offers a booked quote again.
Map<String, dynamic> _quote() => {
  'quoteId': 'qte_promo_${++_quotes}',
  'categoryId': 'economy',
  'total': {'amountMinor': promoFull, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'expiresAt': DateTime.now()
      .toUtc()
      .add(const Duration(minutes: 5))
      .toIso8601String(),
  'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
  'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': 'Medborgarplatsen'},
  'stops': <Object>[],
  'appliedDiscount': promoAppliedDiscount(),
};

Map<String, dynamic> _trip({required bool discountLine}) => {
  'tripId': 'trp_1',
  'status': 'searching',
  'version': 3,
  'sequence': 2,
  'kind': 'live',
  'createdAt': '2026-12-11T10:00:00.000Z',
  'updatedAt': '2026-12-11T10:00:00.000Z',
  'categoryId': 'economy',
  'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
  'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': 'Medborgarplatsen'},
  'stops': <Object>[],
  'fare': {'amountMinor': promoFull, 'currency': 'SEK'},
  'fareLines': [
    {
      'code': 'base',
      'amount': {'amountMinor': promoFull, 'currency': 'SEK'},
    },
    if (discountLine) promoFareLine(),
  ],
  'paymentMethod': 'cash',
  'ratingStatus': 'not_requested',
  'pinRequired': false,
};

Future<RideSnapshot> _book({required bool discountLine}) async {
  final api = ApiClient(
    env: _staging,
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/quotes') {
        return _json({
          'quotes': [_quote()],
        }, 201);
      }
      return _json(_trip(discountLine: discountLine), 201);
    }),
  );
  final quoted = await ApiQuoteRepository(api: api).quote(
    rideType: 'economy',
    distanceMeters: 2500,
    pickup: 'Sergels torg',
    destination: 'Medborgarplatsen',
    pickupPoint: _pickup,
    destinationPoint: _dropoff,
  );
  // The quote: the total stays full, the rider pays total - discount.
  expect(quoted.totalMinor, promoFull);
  expect(quoted.payMinor, promoFull - promoOff);
  final id = await BookingCoordinator(api: api).submitFinding(
    pickupAddress: 'Sergels torg',
    destinationAddress: 'Medborgarplatsen',
    pickupLat: 59.3326,
    pickupLng: 18.0649,
    destinationLat: 59.3143,
    destinationLng: 18.0735,
    rideType: 'economy',
    price: quoted.totalMinor / 100,
    paymentMethod: 'cash',
    quoteId: quoted.id,
    quoteExpiresAt: quoted.expiresAt,
    quoteTotalMinor: quoted.totalMinor,
    quoteCurrency: quoted.currency,
  );
  expect(id, 'trp_1');
  return (await RideSnapshotStore.read())!;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..restoreFromBackend(RideStatus.idle);
    await RideSnapshotStore.clear();
  });

  test('the created trip carries the discount line: saved with the ride, '
      'the fare stays full, the rider pays fare - discount', () async {
    final saved = await _book(discountLine: true);
    expect(saved.rideId, 'trp_1');
    expect(saved.price, promoFull / 100);
    expect(saved.moveraDiscountMinor, promoOff);
    expect(saved.payPrice, (promoFull - promoOff) / 100);
    expect(await savedTripDiscountMinor('trp_1'), promoOff);
    expect(await savedTripDiscountMinor('another'), 0);
  });

  test('the created trip has no discount line: none is saved (the trip is '
      'the source, not the quote)', () async {
    final saved = await _book(discountLine: false);
    expect(saved.price, promoFull / 100);
    expect(saved.moveraDiscountMinor, 0);
    expect(saved.payPrice, promoFull / 100);
    expect(await savedTripDiscountMinor('trp_1'), 0);
  });
}
