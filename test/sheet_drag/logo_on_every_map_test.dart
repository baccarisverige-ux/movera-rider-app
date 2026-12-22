// Plan job 18 (owner 2026-12-22: "make sure the Google is in all the map
// screens"): the logo's corner (the padded map's lower edge) stands on the
// sheet in every frame, on every screen where a sheet covers the map, and
// the map box never leaves a gap over it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

class _Feed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() {}
}

double _top(WidgetTester t, Key k) => t.getRect(find.byKey(k)).top;

/// Fable NO-GO 2026-12-03: real 16 ms frames only (one long pump hides a
/// spring that never gets back).
Future<void> _frames(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 16; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Opens SEARCH at 390x844 (optionally with reduce motion).
Future<FindingDriverController> _openSearch(
  WidgetTester t, {
  bool reduce = false,
  double height = 844,
  Duration priceBumpAfter = const Duration(hours: 1),
}) async {
  t.view.physicalSize = Size(390, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  final server = InProcessMockClient();
  final api = ApiClient(client: server);
  final rt = MockRideRealtime(assignAfter: const Duration(days: 1), api: api);
  server.rides['probe'] = {
    'id': 'probe',
    'status': 'findingDriver',
    'version': 1,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'categoryId': 'economy',
    'paymentMethodId': 'cash',
  };
  AppScope.instance.ride
    ..rideId = 'probe'
    ..status = RideStatus.findingDriver
    ..suppressRestore = false
    ..authoritativeVersion = 1
    ..bookedCategoryId = 'economy'
    ..bookedPaymentMethodId = 'cash';
  final c = FindingDriverController(
    realtime: rt,
    api: api,
    priceBumpAfter: priceBumpAfter,
  );
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, _) => MaterialApp(
        navigatorKey: nav,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: const Scaffold(body: Text('h')),
      ),
    ),
  );
  unawaited(
    nav.currentState!.push(
      RideStageTransition(
        FindingDrivers(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Stockholm C',
          pickupPosition: const LatLng(59.1962, 17.6279),
          destinationPosition: const LatLng(59.33, 18.0587),
          rideType: 'Movera',
          price: 824,
          paymentMethod: 'Cash',
          realtime: rt,
          searchStartedAt: DateTime.now(),
          controller: c,
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    ),
  );
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          return null;
        });
  });

  Future<void> openTrip(WidgetTester t, {bool reduce = false}) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
      id: 'probe2',
    );
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: WaitingForDriver(
          pickupAddress: 'P',
          destinationAddress: 'D',
          pickupPosition: const LatLng(59.33, 18.07),
          destinationPosition: const LatLng(59.34, 18.06),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          driver: const MatchedDriver(id: 'a', firstName: 'Anna'),
          realtime: _Feed(),
        ),
      ),
    );
    await _frames(t, 1500);
  }

  /// The logo's corner on the screen, from the real map place and padding.
  double logo(WidgetTester t) {
    final map = find.byType(CustomGoogleMap);
    return t.getRect(map).bottom -
        t.widget<CustomGoogleMap>(map).padding.bottom;
  }

  void still(WidgetTester t) {
    final pad = t.widget<CustomGoogleMap>(find.byType(CustomGoogleMap)).padding;
    expect(pad.top, pad.bottom, reason: 'the padding never moves the map');
  }

  /// Slides up over all stops and down again; the worst gap in any frame.
  Future<double> slides(WidgetTester t, Key sheet) async {
    var worst = 0.0;
    void read() {
      still(t);
      final gap = _top(t, sheet) - logo(t);
      if (gap.abs() > worst.abs()) worst = gap;
    }

    read();
    for (final by in [-170.0, -170.0, 170.0, 170.0, 170.0]) {
      final g = await t.startGesture(Offset(195, _top(t, sheet) + 11));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(Offset(0, by / 12));
        await t.pump(const Duration(milliseconds: 16));
        read();
      }
      await g.up();
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        read();
      }
    }
    return worst;
  }

  testWidgets('Finding your driver: the logo is on the sheet in every frame', (
    t,
  ) async {
    final c = await _openSearch(t);
    expect(
      await slides(t, const ValueKey('finding-sheet-card')),
      closeTo(0, 1),
    );
    c.dispose();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('the trip: the logo is on the sheet in every frame', (t) async {
    await openTrip(t);
    expect(
      await slides(t, const ValueKey<String>('waiting-sheet-card')),
      closeTo(0, 1),
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
}
