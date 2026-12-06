// Fable G1 (2026-12-06): the guest is this booking's only. A booking left
// without booking (abandoned at Choose your ride, or failed and dropped)
// forgets the guest, so the next booking is "For me"; and the name is sent
// only while the zone's features.guestBooking is on at send time.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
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
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle;
  });
  tearDown(() {
    GuestRiderDraft.instance.featureOn = false;
    AppScope.instance.ride.restoreFromBackend(RideStatus.idle);
    AppScope.instance.ride.rideId = null;
  });

  late List<Map> bodies;
  BookingCoordinator coordinator() {
    bodies = [];
    final api = ApiClient(
      client: MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map);
        return http.Response(jsonEncode({'code': 'UNAVAILABLE'}), 503);
      }),
      env: AppEnv.current,
    );
    return BookingCoordinator(api: api, activeTrips: _NoActive());
  }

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

  test('abandoned at Choose your ride: the next booking is For me and '
      'POST /trips has no guestName', () async {
    // Booking 1: "For Ali", Choose your ride, left without booking.
    await GuestRiderDraft.instance.bookingFlow(() async {
      GuestRiderDraft.instance.choose('Ali Omar');
    });
    // Booking 2: a new trip from Home.
    String? shown = 'not read';
    await GuestRiderDraft.instance.bookingFlow(() async {
      shown = GuestRiderDraft.instance.name;
      await expectLater(book(coordinator()), throwsA(isA<ApiError>()));
    });
    expect(shown, isNull, reason: 'the pill shows "For me"');
    expect(bodies.first.containsKey('guestName'), isFalse);
  });

  test('a new booking forgets a guest left set from before', () async {
    GuestRiderDraft.instance.choose('Ali Omar');
    String? seen = 'not read';
    await GuestRiderDraft.instance.bookingFlow(() async {
      seen = GuestRiderDraft.instance.name;
    });
    expect(seen, isNull);
  });

  test('failed and dropped: back on Home, the guest is gone', () async {
    await GuestRiderDraft.instance.bookingFlow(() async {
      GuestRiderDraft.instance.choose('Ali Omar');
      await expectLater(book(coordinator()), throwsA(isA<ApiError>()));
      expect(bodies.first['guestName'], 'Ali Omar');
    });
    expect(GuestRiderDraft.instance.name, isNull);
  });

  test('flag off with a draft set: no guestName (ride now)', () async {
    GuestRiderDraft.instance.choose('Ali Omar');
    GuestRiderDraft.instance.featureOn = false;
    await expectLater(book(coordinator()), throwsA(isA<ApiError>()));
    expect(bodies.first.containsKey('guestName'), isFalse);
    expect(GuestRiderDraft.instance.nameToSend, isNull);
  });

  test('flag on: the name is sent', () {
    GuestRiderDraft.instance.choose('Ali Omar');
    expect(GuestRiderDraft.instance.nameToSend, 'Ali Omar');
  });
}
