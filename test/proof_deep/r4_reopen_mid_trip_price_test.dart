// Deep check 2026-12-31 (rider app): the app is closed (killed by the phone)
// in the middle of a trip and opened again. Since the booking the server's
// fare grew (paid waiting, 0.18.7 Q5). The saved ride holds the booked price
// and the version last seen; the server's first answer has that same
// version. SAFE behaviour: the trip page shows the server's fare.
// Real classes: pageFor (cold restore), WaitingForDriver, ApiRideRealtime,
// ApiClient. RED = the fault is real.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_tracking_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'r1_upgrade_price_test.dart' show FeedRealtime, booked, sek, staging;

Map<String, Object?> trip(String id, {required int version}) => {
  'tripId': id,
  'kind': 'on_demand',
  'status': 'in_trip',
  'version': version,
  'sequence': version,
  'categoryId': 'economy',
  'fare': sek(28900), // 259 booked + 30 waiting
  'fareLines': [
    {'code': 'base', 'amount': sek(25900)},
    {'code': 'waiting', 'amount': sek(3000)},
  ],
  'paymentMethod': 'cash',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'stops': <Object>[],
  'driver': {'driverId': 'd1', 'firstName': 'Anna'},
  'acceptedAt': DateTime.now().toUtc().toIso8601String(),
  'updatedAt': '2026-12-31T04:00:00Z',
};

RideSnapshot saved(String id) => booked(id).copyWith(
  status: RideStatus.tripInProgress,
  version: 8,
  driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
  });

  for (final version in [8, 9]) {
    test('R4a tracking after a reopen, server version $version (saved 8): '
        'the fare of the trip is taken', () async {
      final rt = FeedRealtime();
      addTearDown(rt.dispose);
      final session = RideSession()
        ..backendReconcile(RideStatus.tripInProgress, id: 'r4', version: 8);
      final t = DriverTrackingController(
        realtime: rt,
        ride: session,
        pickupLat: 59.3326,
        pickupLng: 18.0649,
        destinationLat: 59.3143,
        destinationLng: 18.0735,
      );
      addTearDown(t.dispose);
      t.start(rideId: 'r4', initialStatus: RideStatus.tripInProgress);
      rt.c.add(
        RideRealtimeEvent(
          tripId: 'r4',
          status: RideStatus.tripInProgress,
          sequence: version,
          version: version,
          payload: {wholeProjectionKey: true, fareKey: sek(28900)},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(t.fare, const Money(28900, 'SEK'));
    });
  }

  for (final version in [8, 9]) {
    test('R4c Movera credit after a reopen, server version $version (saved '
        '8): what to pay in the car (239) is known', () async {
      final rt = FeedRealtime();
      addTearDown(rt.dispose);
      final t = DriverTrackingController(
        realtime: rt,
        ride: RideSession()
          ..backendReconcile(RideStatus.tripInProgress, id: 'r4', version: 8),
        pickupLat: 59.3326,
        pickupLng: 18.0649,
        destinationLat: 59.3143,
        destinationLng: 18.0735,
      );
      addTearDown(t.dispose);
      t.start(rideId: 'r4', initialStatus: RideStatus.tripInProgress);
      rt.c.add(
        RideRealtimeEvent(
          tripId: 'r4',
          status: RideStatus.tripInProgress,
          sequence: version,
          version: version,
          payload: {
            wholeProjectionKey: true,
            fareKey: sek(28900),
            moveraCreditKey: sek(5000),
            tripCashToCollectKey: sek(23900),
          },
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(t.payInCar, const Money(23900, 'SEK'));
    });
  }

  for (final version in [8, 9]) {
    testWidgets('R4b the trip page after a reopen, server version $version '
        '(saved 8): says 289 kr', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final id = 'r4b$version';
      var reads = 0;
      final rt = ApiRideRealtime(
        api: ApiClient(
          env: staging,
          client: MockClient.streaming((request, _) async {
            final path = request.url.path;
            if (request.method == 'GET' && path == '/api/v1/trips/$id') {
              reads++;
              return http.StreamedResponse(
                Stream.value(
                  utf8.encode(jsonEncode(trip(id, version: version))),
                ),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"code":"not_found"}')),
              404,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
        connection: RealtimeConnection(),
      );
      await RideSnapshotStore.save(saved(id));
      AppScope.instance.ride
        ..rideId = null
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..suppressRestore = false;
      // The cold restore's own seeding, then its road to the page (with the
      // server feed in place of the demo's).
      RideRestoreCoordinator.instance.pageFor(saved(id));
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, __) =>
              MaterialApp(home: RidePageRoad.of(saved(id), realtime: rt)),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      final shown = tester
          .widgetList<Text>(find.byType(Text, skipOffstage: false))
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .where((t) => t.contains('259') || t.contains('289'))
          .toSet();
      // ignore: avoid_print
      print('REAL v$version after $reads reads: $shown');
      await tester.pumpWidget(const SizedBox());
      rt.dispose();
      await tester.pump(const Duration(seconds: 30));
      expect(reads, greaterThan(0));
      expect(shown.any((t) => t.contains('289')), isTrue);
      expect(shown.any((t) => t.contains('259')), isFalse);
    });
  }
}
