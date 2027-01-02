import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_point.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/motion/motion_engine.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// Owner 2026-12-26 (rider 175): Home's map moves with the rider. The dot
/// stays in the middle; a finger stops it, the position button or a new
/// opening of Home starts it again. The places are made up.
class _Gps extends GeolocatorPlatform {
  final live = StreamController<Position>.broadcast();
  bool allowed = true;
  double lat = 59.3300, lng = 18.0690;
  Position? quick;
  final asked = <LocationSettings?>[];

  Position get position => Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime.now(),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      allowed ? LocationPermission.whileInUse : LocationPermission.denied;
  @override
  Future<LocationPermission> requestPermission() => checkPermission();
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => quick;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    asked.add(locationSettings);
    return live.stream;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late GeolocatorPlatform gpsBefore;
  late GoogleMapsFlutterPlatform mapsBefore;
  late _Gps gps;
  late FakeMapsPlatform maps;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
    gpsBefore = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = gps = _Gps();
    mapsBefore = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = maps = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });
  tearDown(() {
    GeolocatorPlatform.instance = gpsBefore;
    GoogleMapsFlutterPlatform.instance = mapsBefore;
    CustomGoogleMap.debugWaitForMaps = null;
    unawaited(gps.live.close());
  });

  Future<void> frames(WidgetTester t, int count) async {
    for (var i = 0; i < count; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  final button = find.byIcon(Icons.near_me_outlined);
  double metre(double m) => m / 111320;

  CameraPosition camera({
    double north = 0,
    double zoom = homeOpeningZoom,
    double bearing = 0,
  }) => CameraPosition(
    target: LatLng(gps.lat + north, gps.lng),
    zoom: zoom,
    bearing: bearing,
  );

  /// The map tells Home where its camera is, as the plugin does.
  Future<void> report(WidgetTester t, CameraPosition at) async {
    maps.emit(CameraMoveEvent(maps.createdIds.last, at));
    await t.pump();
    await t.pump();
  }

  Future<void> home(
    WidgetTester t,
    Future<void> Function() body, {
    bool located = true,
  }) async {
    gps.allowed = located;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      await frames(t, 20);
      // The dot's pictures decode on a real clock, then the camera is bound.
      bool ready() =>
          gps.live.hasListener &&
          (t.widget<CustomGoogleMap>(find.byType(CustomGoogleMap)).markers ??
                  const <Marker>{})
              .isNotEmpty;
      for (var i = 0; located && i < 20 && !ready(); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await frames(t, 3);
      }
      await frames(t, 20);
      expect(maps.createdIds, isNotEmpty);
      await body();
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 40));
      debugDefaultTargetPlatformOverride = null;
    }
  }

  const onMap = Offset(200, 300);

  /// A finger drags the map; the map follows it by [north] degrees.
  Future<void> drag(WidgetTester t, {double north = .001}) async {
    final g = await t.startGesture(onMap);
    await g.moveBy(const Offset(0, 40));
    await report(t, camera(north: north));
    await g.up();
    await frames(t, 2);
  }

  /// The rider goes [metres] north, as the phone's GPS tells it.
  Future<void> walk(WidgetTester t, double metres, {int wait = 24}) async {
    gps
      ..lat += metre(metres)
      ..live.add(gps.position);
    await frames(t, wait);
  }

  CameraPosition pose() => CameraPosition.fromMap(
    (maps.cameraUpdates.last.update.toJson() as List<Object?>).last,
  )!;

  /// Where the dot is drawn.
  LatLng dot(WidgetTester t) => t
      .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
      .markers!
      .firstWhere((m) => m.markerId == const MarkerId('live_user_location'))
      .position;

  double offMiddle(WidgetTester t) => cameraGapPx(
    pose(),
    CameraPosition(target: dot(t), zoom: homeOpeningZoom),
  );

  testWidgets('no location: nothing follows', (t) async {
    await home(t, located: false, () async {
      final before = maps.cameraUpdates.length;
      gps.live.add(gps.position);
      await frames(t, 20);
      expect(maps.cameraUpdates.length, before);
      expect(gps.asked, isEmpty, reason: 'no location stream');
    });
  });

  testWidgets('the dot stays in the middle on every step of the way, flat, at '
      'the opening\'s zoom, without a touch and without a button', (t) async {
    await home(t, () async {
      await walk(t, 14);
      for (var fix = 0; fix < 5; fix++) {
        gps
          ..lat += metre(14)
          ..live.add(gps.position);
        var before = pose().target.latitude;
        for (var i = 0; i < 20; i++) {
          // A glide that turns to a newer position reads the real clock.
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await t.pump(const Duration(milliseconds: 50));
          expect(offMiddle(t), lessThan(1), reason: 'fix $fix, step $i');
          final now = pose().target.latitude;
          expect(now, greaterThanOrEqualTo(before - 1e-9), reason: 'forward');
          expect(now - before, lessThan(metre(6)), reason: 'no jump');
          before = now;
        }
      }
      await frames(t, 24);
      expect(pose().target.latitude, closeTo(gps.lat, 1e-6));
      expect(pose().zoom, homeOpeningZoom);
      expect(pose().tilt, 0);
      expect(pose().bearing, 0);
      expect(button, findsNothing);
    });
  });

  testWidgets('a finger that moves the map stops it, for good', (t) async {
    await home(t, () async {
      await walk(t, 14);
      await drag(t);
      expect(button, findsOneWidget);
      final before = maps.cameraUpdates.length;
      for (var i = 0; i < 4; i++) {
        await walk(t, 14);
      }
      // Longer than the 12 s the trip maps wait.
      await frames(t, 260);
      await walk(t, 14);
      expect(maps.cameraUpdates.length, before);
      expect(button, findsOneWidget);
    });
  });

  testWidgets('nothing moves under a finger that only rests on the map; then '
      'the map goes on, without a jump', (t) async {
    await home(t, () async {
      await walk(t, 14);
      final g = await t.startGesture(onMap);
      final before = maps.cameraUpdates.length;
      // Wider steps since the map opens farther out (zoom 13.77): as many
      // points on the screen as it takes for a glide. 60 m are now the 10
      // points that 10 m were at zoom 16.37; the whole way is 90 m.
      await walk(t, 30);
      await walk(t, 30);
      expect(maps.cameraUpdates.length, before);
      await g.up();
      gps
        ..lat += metre(30)
        ..live.add(gps.position);
      var last = pose().target.latitude;
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        final now = pose().target.latitude;
        expect(now - last, lessThan(metre(60)), reason: 'step $i');
        last = now;
      }
      await frames(t, 20);
      expect(offMiddle(t), lessThan(1));
      expect(button, findsNothing);
    });
  });

  testWidgets('the button brings the default view back and following starts '
      'again, also when the rider moves during the glide', (t) async {
    await home(t, () async {
      await drag(t, north: .004);
      await walk(t, 14);
      await t.tap(button);
      await t.pump(const Duration(milliseconds: 60));
      await walk(t, 14, wait: 40);
      expect(button, findsNothing, reason: 'it arrived at the moving rider');
      expect(offMiddle(t), lessThan(1));
      expect(pose().zoom, homeOpeningZoom);
      await walk(t, 14);
      expect(offMiddle(t), lessThan(1));
      expect(pose().target.latitude, closeTo(gps.lat, 1e-6));
    });
  });

  testWidgets('a glide back that a finger cut short does not follow', (
    t,
  ) async {
    await home(t, () async {
      await drag(t, north: .004);
      await t.tap(button);
      await t.pump(const Duration(milliseconds: 60));
      final g = await t.startGesture(onMap);
      await frames(t, 20);
      await g.up();
      final before = maps.cameraUpdates.length;
      await walk(t, 14);
      expect(maps.cameraUpdates.length, before);
      expect(button, findsOneWidget);
    });
  });

  testWidgets(
    'the sheet does not move the map, and following goes on over it',
    (t) async {
      await home(t, () async {
        await walk(t, 14);
        final before = maps.cameraUpdates.length;
        final sheet = find.byKey(const ValueKey('home-sheet-surface'));
        for (final dy in [-300.0, 300.0]) {
          await t.flingFrom(
            t.getRect(sheet).topLeft + const Offset(40, 12),
            Offset(0, dy),
            2000,
          );
          await frames(t, 30);
        }
        expect(maps.cameraUpdates.length, before);
        await walk(t, 14);
        expect(offMiddle(t), lessThan(1));
      });
    },
  );

  testWidgets('a first exact position within 30 m of the quick one: the map '
      'glides to it, it does not jump', (t) async {
    gps.quick = gps.position;
    final from = gps.lat;
    gps.lat += metre(20);
    await home(t, () async {
      expect(pose().target.latitude, closeTo(gps.lat, 1e-6));
      final way = [
        for (final u in maps.cameraUpdates)
          CameraPosition.fromMap(
            (u.update.toJson() as List<Object?>).last,
          )!.target.latitude,
      ];
      expect(
        way.where((at) => at > from + 1e-7 && at < gps.lat - 1e-7),
        isNotEmpty,
        reason: 'steps in between',
      );
      expect(button, findsNothing);
    });
  });

  testWidgets('no more exact and no more frequent location than before', (
    t,
  ) async {
    await home(t, () async {
      await walk(t, 14);
      expect(gps.asked, hasLength(1));
      expect(gps.asked.single!.accuracy, LocationAccuracy.bestForNavigation);
      expect(gps.asked.single!.distanceFilter, 8);
    });
  });

  group('one even glide until about the next position', () {
    final t0 = DateTime(2026, 12, 26, 12);
    LocationPoint fix(double lat, DateTime at) => LocationPoint(
      point: GeoPoint(lat, 18.06),
      timestamp: at,
      accuracyMeters: 5,
    );

    test('a position a second: even speed the whole second', () {
      final engine = MotionEngine();
      for (var s = 0; s < 3; s++) {
        final at = t0.add(Duration(seconds: s));
        engine.ingest(fix(59.33 + s * .0001, at), now: at);
      }
      final start = t0.add(const Duration(seconds: 2));
      double at(int ms) => engine
          .poseAt(start.add(Duration(milliseconds: ms)))!
          .position
          .latitude;
      expect(at(0), closeTo(59.3301, 1e-9));
      expect(at(250), closeTo(59.330125, 1e-9));
      expect(at(500), closeTo(59.33015, 1e-9));
      expect(at(1000), closeTo(59.3302, 1e-9));
    });

    test('never longer than a second, never shorter than before', () {
      for (final (gap, span) in const [(6000, 1000), (700, 700), (200, 420)]) {
        final engine = MotionEngine();
        engine.ingest(fix(59.33, t0), now: t0);
        final at = t0.add(Duration(milliseconds: gap));
        engine.ingest(fix(59.34, at), now: at);
        final end = at.add(Duration(milliseconds: span));
        expect(engine.poseAt(end)!.progress, 1);
        expect(
          engine
              .poseAt(end.subtract(const Duration(milliseconds: 20)))!
              .progress,
          lessThan(1),
        );
      }
    });
  });
}
