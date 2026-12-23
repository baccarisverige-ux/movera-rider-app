import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/domain/nearby_vehicle.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

String _encode(List<LatLng> points) {
  final out = StringBuffer();
  var lat = 0;
  var lng = 0;
  void value(int v) {
    var x = v < 0 ? ~(v << 1) : v << 1;
    while (x >= 0x20) {
      out.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    out.writeCharCode(x + 63);
  }

  for (final p in points) {
    final la = (p.latitude * 1e5).round();
    final ln = (p.longitude * 1e5).round();
    value(la - lat);
    value(ln - lng);
    lat = la;
    lng = ln;
  }
  return out.toString();
}

class _Location extends SearchingRiderLocation {
  const _Location(this.fix);
  final LatLng? fix;
  @override
  Future<GeoPoint?> current() async => switch (fix) {
    final p? => GeoPoint(p.latitude, p.longitude),
    null => null,
  };
  @override
  Future<GeoPoint?> request() => current();
}

/// A road of 400 points from the pickup to the drop-off.
final _road = [
  for (var i = 0; i < 400; i++)
    LatLng(
      59.3326 - 0.0183 * i / 399,
      18.0649 + 0.0086 * i / 399 + (i.isOdd ? 0.0001 : 0),
    ),
];

/// Plan job 9 (B20): a count only, no fix and no proof of the freeze. How
/// often "Finding your driver" builds the route line again in one second
/// while the route does not change.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
  });
  tearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);

  Future<FindingDriverController> open(
    WidgetTester tester, {
    required SearchingRiderLocation location,
  }) async {
    const rideId = 'plan-job-9';
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    final server = InProcessMockClient();
    final api = ApiClient(client: server);
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    server.rides[rideId] = {
      'id': rideId,
      'status': 'findingDriver',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'categoryId': 'economy',
      'paymentMethodId': 'cash',
    };
    AppScope.instance.ride
      ..rideId = rideId
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = 1
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    unawaited(
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Pickup 1',
            destinationAddress: 'Destination 2',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: 200,
            paymentMethod: 'Pay in car',
            paymentMethodId: 'cash',
            realtime: realtime,
            searchStartedAt: DateTime.now(),
            controller: controller,
            riderLocation: location,
            routePolyline: _encode(_road),
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return controller;
  }

  Future<int> countOneSecond(
    WidgetTester tester, {
    void Function()? start,
    void Function()? onPump,
  }) async {
    Set<Polyline> line() =>
        tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap)).polylines!;
    var last = line();
    final points = [for (final p in last) p.points];
    expect(last, isNotEmpty, reason: 'set-up: the road is drawn');
    start?.call();
    // The next search tick takes the car's new place: look at 3 s and
    // answer the busiest second.
    final at = <int>[];
    for (var i = 0; i < 300; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      onPump?.call();
      final now = line();
      if (!identical(now, last)) at.add(i);
      last = now;
    }
    var built = 0;
    for (final from in at) {
      final n = at.where((i) => i >= from && i < from + 100).length;
      if (n > built) built = n;
    }
    expect([for (final p in last) p.points], points, reason: 'same route');
    return built;
  }

  testWidgets('a moving car (demo only: the live app asks for no cars here)', (
    tester,
  ) async {
    final c = await open(tester, location: _Location(_road.first));
    NearbyVehicle car(double lat) =>
        NearbyVehicle(id: 'car', latitude: lat, longitude: 18.066);
    c.nearby = [car(59.3330)];
    await tester.pump(const Duration(seconds: 1));
    final built = await countOneSecond(
      tester,
      start: () => c.nearby = [car(59.3345)],
    );
    debugPrint('JOB 9 moving car: route line built $built times in 1 s');
    expect(built, greaterThan(1));
  });

  testWidgets('no car, location known', (tester) async {
    await open(tester, location: _Location(_road.first));
    final built = await countOneSecond(tester);
    debugPrint('JOB 9 no car, location: route line built $built times in 1 s');
    expect(built, 0);
  });

  // Job 16 (#850, joined by session G; leading session 2026-12-22 18:55):
  // the grey pin no longer pulses by building the map again. Only its own
  // marker changes, about 10 times a second, and the route line is built
  // 0 times. Stricter than the old 2 to 3 builds for the same job 9 goal:
  // nothing heavy while the rider waits.
  testWidgets('no car, no location: the grey pin moves, the route line rests', (
    tester,
  ) async {
    await open(tester, location: _Location(null));
    Marker? greyPin() {
      final marks = tester
          .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
          .markers;
      for (final m in marks ?? const <Marker>{}) {
        if (m.markerId == const MarkerId('rider-unknown')) return m;
      }
      return null;
    }

    bool hasWave() =>
        tester
            .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
            .markers
            ?.any((m) => m.markerId == const MarkerId('rider-wave')) ??
        false;

    // The pin's pictures are drawn for real (image work), outside the
    // test clock: let them finish, as job16_rider_pin_test.dart does.
    for (var i = 0; i < 300 && !hasWave(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(greyPin(), isNotNull, reason: 'set-up: the grey pin is drawn');
    expect(hasWave(), isTrue, reason: 'set-up: the pin moves');
    var changes = 0;
    var last = greyPin()!.icon;
    final built = await countOneSecond(
      tester,
      onPump: () {
        final now = greyPin()?.icon;
        if (now != null && now != last) changes++;
        if (now != null) last = now;
      },
    );
    // countOneSecond looks at 3 s: changes per second.
    final perSecond = changes / 3;
    debugPrint(
      'JOB 9 grey pin: route line built $built times in 1 s, '
      'pin changed ${perSecond.toStringAsFixed(1)} times a second',
    );
    expect(built, 0);
    expect(perSecond, inInclusiveRange(8, 11));
  });
}
