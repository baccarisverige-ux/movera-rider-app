// Point 18 (owner 2026-12-23: "Not only for the home screen page"): on every
// screen of a ride the logo stands on the sheet in every frame of a drag, a
// swipe and a turn back, read from what the map was told ([LogoProbe]); the
// map's picture stands still, or goes up with a sheet over half the map.
// Home, Set pickup and the airport map have their own tests.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show GoogleMap;
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/pickup_edit_card.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/logo_probe.dart';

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

class _NoFix extends SearchingRiderLocation {
  @override
  Future<GeoPoint?> current() async => null;
  @override
  Future<GeoPoint?> request() async => null;
}

class _Editor extends SearchingPickupEditor {
  @override
  Future<String?> addressAt(GeoPoint point) async => 'Sveavägen 46';
  @override
  Future<RouteChangeQuote?> quote(
    RideSnapshot ride,
    String address,
    GeoPoint point,
  ) async => RouteChangeQuote(
    pickupAddress: address,
    pickupPoint: point,
    destinationAddress: 'Stockholm C',
    destinationPoint: const GeoPoint(59.33, 18.0587),
    stops: const [],
    oldPriceKr: 824,
    newPriceKr: 840,
  );
}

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
  Size size = const Size(390, 844),
  double text = 1,
  Duration priceBumpAfter = const Duration(hours: 1),
}) async {
  t.view.physicalSize = size;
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
          data: MediaQuery.of(ctx).copyWith(
            disableAnimations: reduce,
            textScaler: TextScaler.linear(text),
          ),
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
          riderLocation: _NoFix(),
          pickupEditor: _Editor(),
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
  late FakeMapsPlatform maps;
  setUp(() {
    GoogleMapsFlutterPlatform.instance = maps = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          return null;
        });
  });

  Future<void> openTrip(
    WidgetTester t, {
    bool reduce = false,
    RideStatus status = RideStatus.driverAssigned,
    Size size = const Size(390, 844),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(status, id: 'probe2');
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

  /// Up over all stops and down again, a turn back, then a swipe.
  Future<void> everyWay(WidgetTester t, Finder sheet) async {
    final probe = LogoProbe(t, maps);
    expect(probe.gapTo(sheet), closeTo(0, 1), reason: 'as opened');
    final tops = <double>{};
    for (final by in [-170.0, -170.0, 170.0, 170.0, 170.0]) {
      expect(await probe.slide(sheet, by), closeTo(0, 1), reason: 'drag $by');
      tops.add(t.getRect(sheet).top.roundToDouble());
    }
    expect(tops.length, greaterThan(1), reason: 'the sheet really moved');
    expect(
      await probe.slide(sheet, -240, back: true),
      closeTo(0, 1),
      reason: 'turned back',
    );
    for (final by in [-150.0, 150.0]) {
      expect(
        await probe.slide(sheet, by, parts: 4),
        closeTo(0, 1),
        reason: 'swipe $by',
      );
    }
    expect(probe.padding.top, probe.padding.bottom, reason: 'a still map');
  }

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets('Finding your driver: the logo is one part with the sheet, '
        '$size', (t) async {
      final c = await _openSearch(t, size: size);
      await everyWay(t, find.byKey(const ValueKey('finding-sheet-card')));
      c.dispose();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });

    for (final status in const [
      RideStatus.driverAssigned,
      RideStatus.driverWaiting,
      RideStatus.tripStarted,
    ]) {
      testWidgets('the trip (${status.name}): the logo is one part with the '
          'sheet, $size', (t) async {
        await openTrip(t, status: status, size: size);
        final arrived = find.byType(DriverArrivedSheet);
        expect(
          arrived.evaluate().isNotEmpty,
          status == RideStatus.driverWaiting,
        );
        if (status == RideStatus.driverWaiting) {
          // "Your driver is here" is a sheet over the map too.
          final both = find.byWidgetPredicate(
            (w) =>
                w is DriverArrivedSheet ||
                w.key == const ValueKey('waiting-sheet-card'),
          );
          expect(await LogoProbe(t, maps).worst(both, 40), closeTo(0, 1));
          await t.tapAt(const Offset(200, 60));
          await _frames(t, 800);
          expect(arrived, findsNothing);
        }
        await everyWay(t, find.byKey(const ValueKey('waiting-sheet-card')));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      });
    }
  }

  for (final (size, text) in const [
    (Size(390, 844), 1.0),
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.35),
    (Size(360, 640), 2.0),
  ]) {
    testWidgets('Change pickup while searching: the logo stands on the card, '
        '$size text $text', (t) async {
      final c = await _openSearch(t, size: size, text: text);
      final probe = LogoProbe(t, maps);
      // The pin's picture is drawn off the test clock.
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      t
          .widget<GoogleMap>(find.byType(GoogleMap))
          .markers
          .firstWhere((m) => m.markerId.value == 'pickup-adjust')
          .onTap!();
      await t.pump();
      final card = find.byType(PickupEditCard);
      expect(await probe.worst(card, 40), closeTo(0, 1), reason: 'card');
      final small = t.getSize(card).height;
      final box = probe.box;
      // Beyond the free zone the card gets its price and grows.
      final id = maps.createdIds.last;
      maps
        ..emit(
          CameraMoveEvent(
            id,
            const CameraPosition(target: LatLng(59.21, 17.65), zoom: 16),
          ),
        )
        ..emit(CameraIdleEvent(id));
      expect(await probe.worst(card, 40), closeTo(0, 1), reason: 'price');
      expect(t.getSize(card).height, greaterThan(small));
      expect(probe.box, box, reason: 'the ground under the pin stays');
      c.dispose();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }
}
