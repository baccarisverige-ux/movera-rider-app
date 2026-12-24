// LOC-6b (Rules plan/reports/rider-location/PLAN.md; Fable B's red test 4):
// a ride booked for another person (guest booking, guestName). The phone
// in hand is the booker's, not the guest's: it must not offer "You are
// X m from your pickup" (it would move the guest's pickup to the booker)
// and must not offer "Share my location" (the driver would drive to the
// booker). The ride screen shows neither; an own ride keeps both.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> rideScreen(WidgetTester t, String trip) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle)
      ..restoreFromBackend(RideStatus.driverAssigned, id: trip);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold()));
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const WaitingForDriver(
            pickupAddress: 'A',
            destinationAddress: 'B',
            pickupPosition: LatLng(59.3293, 18.0686),
            destinationPosition: LatLng(59.3326, 18.0649),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Apple Pay',
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    (AppScope.instance.rideRealtime as MockRideRealtime).emit(
      RideStatus.driverAssigned,
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> end(WidgetTester t) async {
    final realtime = AppScope.instance.rideRealtime as MockRideRealtime;
    realtime.holdAssignment();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    realtime.holdAssignment();
    GuestNames.instance.clearForTest();
  }

  testWidgets('an own ride: the location tools are there (as today)', (
    t,
  ) async {
    GuestNames.instance.clearForTest();
    await rideScreen(t, 'trp_own');
    expect(find.byType(RideLocationTools), findsOneWidget);
    await end(t);
  });

  testWidgets('a guest ride: no pickup banner and no share switch from the '
      'booker\'s phone', (t) async {
    GuestNames.instance.clearForTest();
    GuestNames.instance.remember('trp_guest', 'Alva');
    await rideScreen(t, 'trp_guest');
    expect(
      find.byType(RideLocationTools),
      findsNothing,
      reason: 'the booker is offered to move or share the guest\'s place',
    );
    expect(find.byKey(const Key('share-location-switch')), findsNothing);
    await end(t);
  });

  testWidgets('the guest name arrives later (read back from the server): '
      'the tools go away', (t) async {
    GuestNames.instance.clearForTest();
    await rideScreen(t, 'trp_late');
    expect(find.byType(RideLocationTools), findsOneWidget);
    GuestNames.instance.remember('trp_late', 'Alva');
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(RideLocationTools), findsNothing);
    await end(t);
  });

  testWidgets('no demo: the guest name comes in the server\'s own trip '
      '(TripProjection.guestName, server src/trips/projection.ts:431) '
      'through the app\'s own reading of it', (t) async {
    GuestNames.instance.clearForTest();
    await rideScreen(t, 'trp_srv');
    expect(find.byType(RideLocationTools), findsOneWidget);
    // The rider's view of an accepted ride, as the server sends it.
    RideProjection.toSnapshot({
      'tripId': 'trp_srv',
      'status': 'driver_to_pickup',
      'version': 4,
      'pickup': {'lat': 59.3293, 'lng': 18.0686, 'address': 'A'},
      'dropoff': {'lat': 59.3326, 'lng': 18.0649, 'address': 'B'},
      'guestName': 'Alva',
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(RideLocationTools), findsNothing);
    await end(t);
  });
}
