import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/routing_service.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_tracking_controller.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../fixtures/fake_maps_platform.dart';
import 'leg_route_171_fixtures.dart';

/// Owner 2026-12-10 (map cars): between two fixes the assigned driver's car
/// drives the stored legRoute line (the fix projected on it), round the
/// corners, never straight across the blocks; off the line it eases
/// straight as before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  const tripId = 'trp_171';
  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );

  late GoogleMapsFlutterPlatform previousMaps;
  late int routeCalls;
  Completer<void>? postGate;

  setUp(() {
    LegRouteHub.clear();
    previousMaps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    routeCalls = 0;
    postGate = null;
    final routing = RoutingService(
      api: ApiClient(
        env: staging,
        client: MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path.endsWith('/routes')) {
            routeCalls++;
            final gate = postGate;
            if (gate != null) await gate.future;
          }
          return http.Response('{}', 500);
        }),
      ),
    );
    RoutingService.defaultProvider = () => routing;
  });
  tearDown(() {
    RoutingService.defaultProvider = null;
    CustomGoogleMap.debugWaitForMaps = null;
    GoogleMapsFlutterPlatform.instance = previousMaps;
    LegRouteHub.clear();
  });

  DriverTrackingController tracking(RideStatus status, LatLng car) {
    final t = DriverTrackingController(
      realtime: MockRideRealtime(api: ApiClient(client: InProcessMockClient())),
      pickupLat: pickupPoint.latitude,
      pickupLng: pickupPoint.longitude,
      destinationLat: dropoffPoint.latitude,
      destinationLng: dropoffPoint.longitude,
      persistRideSnapshot: false,
    );
    t.status = status;
    t.eta = DriverEta(
      seconds: 240,
      latitude: car.latitude,
      longitude: car.longitude,
    );
    return t;
  }

  Future<void> pumpMap(
    WidgetTester tester,
    DriverTrackingController t, {
    String? rideId = tripId,
    LatLng destination = dropoffPoint,
    ValueChanged<List<GeoPoint>>? onTripRoute,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, __) => MaterialApp(
          home: Scaffold(
            body: debugWaitingRideMap(
              tracking: t,
              rideId: rideId,
              pickup: pickupPoint,
              destination: destination,
              onTripRoute: onTripRoute,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  LatLng driverAt(WidgetTester tester) => tester
      .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
      .markers!
      .singleWhere((m) => m.markerId.value == 'driver')
      .position;

  /// Metres from [p] to the pickup leg's road line.
  double offRoad(LatLng p) {
    const frame = MeterFrame(GeoPoint(59.3400, 18.0500));
    final road = CarPath([
      for (final q in pickupLegPoints)
        frame.toMeters(GeoPoint(q.latitude, q.longitude)),
    ], cornerRadius: 0.1);
    final m = frame.toMeters(GeoPoint(p.latitude, p.longitude));
    return (road.at(road.project(m)).point - m).length;
  }

  Future<void> newFix(
    WidgetTester tester,
    DriverTrackingController t,
    LatLng at,
  ) async {
    t.eta = DriverEta(
      seconds: 200,
      latitude: at.latitude,
      longitude: at.longitude,
    );
    final state = tester.state(
      find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_WaitingRideMap',
      ),
    );
    (state as dynamic).paintIfDue();
    await tester.pump();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  }

  /// One step: real time passes too, since the map throttles marker
  /// redraws on the wall clock (50 ms).
  Future<void> step(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 55)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  /// The driver's positions while it moves to its next fix.
  Future<List<LatLng>> follow(WidgetTester tester) async {
    final seen = <LatLng>[];
    for (var i = 0; i < 40; i++) {
      await step(tester);
      final p = driverAt(tester);
      if (seen.isEmpty || seen.last != p) seen.add(p);
    }
    return seen;
  }

  testWidgets('the car drives the legRoute round the corner between two '
      'fixes', (tester) async {
    LegRouteHub.offerLeg(tripId, LegRoute.tryParse(pickupLegJson())!);
    final t = tracking(RideStatus.driverArriving, carPoint);
    await pumpMap(tester, t);
    expect(driverAt(tester), carPoint);
    // The next fix is past the first corner (59.3400, 18.0560), on the
    // diagonal street: a straight ease would cut across the block (more
    // than 60 m off the road half way).
    const next = LatLng(59.3380, 18.0580);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await newFix(tester, t, next);
    final seen = await follow(tester);
    expect(seen.length, greaterThan(3), reason: 'it moved in steps: $seen');
    for (final p in seen) {
      expect(offRoad(p), lessThan(12), reason: 'on the road: $p');
    }
    expect(seen.last.latitude, closeTo(next.latitude, 0.00005));
    expect(seen.last.longitude, closeTo(next.longitude, 0.00005));
    await unmount(tester);
  });

  testWidgets('a fix far from the line eases straight, as before', (
    tester,
  ) async {
    LegRouteHub.offerLeg(tripId, LegRoute.tryParse(pickupLegJson())!);
    final t = tracking(RideStatus.driverArriving, carPoint);
    await pumpMap(tester, t);
    // 600 m north of the line: not on it.
    const off = LatLng(59.3454, 18.0520);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await newFix(tester, t, off);
    final seen = await follow(tester);
    final inBetween = seen.where((p) => p != carPoint && p != off).toList();
    expect(inBetween, isNotEmpty);
    for (final mid in inBetween) {
      // On the straight line between the two points.
      final fLat =
          (mid.latitude - carPoint.latitude) /
          (off.latitude - carPoint.latitude);
      final fLng =
          (mid.longitude - carPoint.longitude) /
          (off.longitude - carPoint.longitude);
      expect(fLat, closeTo(fLng, 0.02));
    }
    expect(seen.last, off);
    await unmount(tester);
  });
}
