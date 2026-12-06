// Guest booking R1 / R7 / R9 (contract v0.18.205): the guest name goes in
// the POST /trips body (ride now and booked ride), never in a quote; a
// retry sends the same name under the same key; the draft is forgotten
// once the ride is booked, and nothing is written to the phone.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoActive implements ActiveTripRepository {
  @override
  Future<RideSnapshot?> fetchActive() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    GuestRiderDraft.instance.clear();
    GuestRiderDraft.instance.featureOn = true;
    GuestNames.instance.clearForTest();
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle;
  });
  tearDown(() {
    GuestRiderDraft.instance.featureOn = false;
    AppScope.instance.ride.restoreFromBackend(RideStatus.idle);
    AppScope.instance.ride.rideId = null;
  });

  Map<String, dynamic> body({String? guestName}) =>
      BookingCoordinator.contractTripBody(
        quoteId: 'q',
        categoryId: 'standard',
        paymentMethod: 'cash',
        pickupLat: 59.3,
        pickupLng: 18.0,
        destinationLat: 59.4,
        destinationLng: 18.1,
        guestName: guestName,
      );

  test('contract body: guestName only when a guest rides', () {
    expect(body().containsKey('guestName'), isFalse);
    expect(body(guestName: 'Ali Omar')['guestName'], 'Ali Omar');
  });

  test('features.guestBooking absent = off', () {
    final config = RiderAppConfig.fromJson({'version': 1, 'currency': 'SEK'});
    expect(config?.feature('guestBooking') ?? false, isFalse);
    expect(guestBookingOn(null), isFalse);
    expect(guestBookingOn(config), isFalse);
  });

  Future<String> book(BookingCoordinator booking) => booking.submitFinding(
    pickupAddress: 'A',
    destinationAddress: 'B',
    pickupLat: 59.3293,
    pickupLng: 18.0686,
    destinationLat: 59.34,
    destinationLng: 18.07,
    rideType: 'standard',
    price: 120,
    paymentMethod: 'cash',
    quoteId: 'q1',
    quoteSignedPayload: 'sig',
    quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
    quoteTotalMinor: 12000,
  );

  test('R9: a retry sends the same name under the same key', () async {
    final keys = <String?>[];
    final bodies = <Map>[];
    final api = ApiClient(
      client: MockClient((req) async {
        keys.add(req.headers['Idempotency-Key']);
        bodies.add(jsonDecode(req.body) as Map);
        return http.Response(jsonEncode({'code': 'UNAVAILABLE'}), 503);
      }),
      env: AppEnv.current,
    );
    GuestRiderDraft.instance.choose('Ali Omar');
    final booking = BookingCoordinator(api: api, activeTrips: _NoActive());
    await expectLater(book(booking), throwsA(isA<ApiError>()));
    await expectLater(book(booking), throwsA(isA<ApiError>()));
    expect(keys.toSet(), hasLength(1));
    expect(bodies.map((b) => b['guestName']).toSet(), {'Ali Omar'});
    // Not booked: the guest stays chosen for the next try.
    expect(GuestRiderDraft.instance.name, 'Ali Omar');
  });

  test('R7: booked -> the draft is forgotten, the trip keeps the name in '
      'memory only, nothing is written to the phone', () async {
    final api = ApiClient(
      client: MockClient((req) async {
        final sent = jsonDecode(req.body) as Map;
        return http.Response(
          jsonEncode({
            'ride': {
              'id': 'r1',
              'status': 'searching',
              'version': 1,
              'guestName': sent['guestName'],
            },
          }),
          201,
        );
      }),
      env: AppEnv.current,
    );
    GuestRiderDraft.instance.choose('Ali Omar');
    final booking = BookingCoordinator(api: api, activeTrips: _NoActive());
    final id = await book(booking);
    expect(GuestRiderDraft.instance.name, isNull);
    expect(GuestNames.instance.of(id), 'Ali Omar');
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      expect('${prefs.get(k)}', isNot(contains('Ali Omar')), reason: k);
    }
  });

  test('me: no guestName in the body', () async {
    final bodies = <Map>[];
    final api = ApiClient(
      client: MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map);
        return http.Response(jsonEncode({'code': 'UNAVAILABLE'}), 503);
      }),
      env: AppEnv.current,
    );
    final booking = BookingCoordinator(api: api, activeTrips: _NoActive());
    await expectLater(book(booking), throwsA(isA<ApiError>()));
    expect(bodies.first.containsKey('guestName'), isFalse);
  });

  test('GuestNames reads guestName from any trip read', () {
    GuestNames.instance.readTrip({'tripId': 't1', 'guestName': 'Ali Omar'});
    GuestNames.instance.readTrip({'id': 't2'});
    expect(GuestNames.instance.of('t1'), 'Ali Omar');
    expect(GuestNames.instance.of('t2'), isNull);
    GuestNames.instance.readTrip({'id': 't1', 'guestName': 42});
    expect(GuestNames.instance.of('t1'), 'Ali Omar');
  });
}
