import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/map_camera_controller.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// Owner 2026-12-26 on Home's map: "Keep zoom like this by default", "no
/// position botton when it's the default zoom", "Botton back when move map by
/// finger". Only a finger on the map brings the button; a tap on it brings
/// back exactly the opening's zoom and place. The places are made up.
class _Gps extends GeolocatorPlatform {
  final live = StreamController<Position>.broadcast();
  bool allowed = true;
  double lat = 59.3300, lng = 18.0690;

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
  }) async => null;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      live.stream;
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
      for (var i = 0; located && i < 10 && !gps.live.hasListener; i++) {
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

  List<Object?> lastPlace() {
    final update = maps.cameraUpdates.last.update.toJson() as List<Object?>;
    final pose = update.last! as Map<Object?, Object?>;
    return [pose['target'], pose['zoom'], pose['tilt'], pose['bearing']];
  }

  // First: later tests leave a position known for the session.
  testWidgets('no location: no button, also after a drag; the map shows the '
      'whole city as before', (t) async {
    await home(t, located: false, () async {
      expect(
        t
            .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
            .initialPosition!
            .zoom,
        11.7,
      );
      await drag(t, north: .05);
      expect(button, findsNothing);
    });
  });

  testWidgets('Home opens at the owner\'s street zoom on the rider, flat, with '
      'no position button', (t) async {
    await home(t, () async {
      final born = t
          .widget<CustomGoogleMap>(find.byType(CustomGoogleMap))
          .initialPosition!;
      expect(born.zoom, 16.37);
      expect(born.target, LatLng(gps.lat, gps.lng));
      expect(tiltForZoom(born.zoom), 0);
      expect(button, findsNothing);
    });
  });

  testWidgets('a drag brings the button; a tap brings back exactly the '
      'opening\'s zoom and place, then it is gone', (t) async {
    await home(t, () async {
      await drag(t);
      expect(button, findsOneWidget);
      await frames(t, 40);
      expect(button, findsOneWidget, reason: 'it stays until the tap');
      await t.tap(button);
      await t.pump(const Duration(milliseconds: 60));
      expect(button, findsOneWidget, reason: 'the glide is still on its way');
      await frames(t, 40);
      expect(lastPlace(), [
        [gps.lat, gps.lng],
        homeOpeningZoom,
        0.0,
        0.0,
      ]);
      expect(button, findsNothing);
      // And a finger brings it again.
      await drag(t);
      expect(button, findsOneWidget);
    });
  });

  // "New rider design" (film hem-sheet): it goes away with the map.
  testWidgets('the sheet up to full: the button fades away and takes no tap; '
      'down again it is back', (t) async {
    await home(t, () async {
      await drag(t);
      expect(button.hitTestable(), findsOneWidget);
      double seen() => button.evaluate().isEmpty
          ? 0
          : t
                .widget<Opacity>(
                  find
                      .ancestor(of: button, matching: find.byType(Opacity))
                      .first,
                )
                .opacity;
      expect(seen(), 1);
      final on = <double>[];
      final top = t
          .getRect(find.byKey(const ValueKey('home-sheet-surface')))
          .top;
      final g = await t.startGesture(Offset(200, top + 12));
      for (var y = top; y > 20; y -= 12) {
        await g.moveBy(const Offset(0, -12));
        await t.pump(const Duration(milliseconds: 16));
        on.add(seen());
      }
      await g.up();
      await frames(t, 20);
      on.add(seen());
      expect(on.where((o) => o > 0 && o < 1), isNotEmpty, reason: '$on');
      expect(on.last, 0);
      expect(button, findsNothing);
      await t.timedDragFrom(
        const Offset(200, 20),
        const Offset(0, 500),
        const Duration(milliseconds: 300),
      );
      await frames(t, 30);
      expect(seen(), 1);
      expect(button.hitTestable(), findsOneWidget);
    });
  });

  testWidgets('a pinch in at the same place brings the button', (t) async {
    await home(t, () async {
      final a = await t.startGesture(onMap, pointer: 7);
      final b = await t.startGesture(onMap + const Offset(60, 0), pointer: 8);
      await b.moveBy(const Offset(40, 0));
      await report(t, camera(zoom: homeOpeningZoom + .6));
      await b.up();
      await a.up();
      await frames(t, 2);
      expect(button, findsOneWidget);
    });
  });

  testWidgets('a double tap that zooms brings the button', (t) async {
    await home(t, () async {
      await t.tapAt(onMap);
      await t.pump(const Duration(milliseconds: 120));
      await t.tapAt(onMap);
      await report(t, camera(zoom: homeOpeningZoom + 1));
      expect(button, findsOneWidget);
    });
  });

  testWidgets('no button: a touch, or a drag so small nothing changed', (
    t,
  ) async {
    await home(t, () async {
      await t.tapAt(onMap);
      await report(t, camera());
      expect(button, findsNothing);
      // Two points of map at this zoom.
      final twoPoints =
          2 * 360 / (256 * math.pow(2, homeOpeningZoom)) * math.cos(1.035);
      await drag(t, north: twoPoints);
      expect(button, findsNothing);
    });
  });

  testWidgets('no button for the GPS or the app\'s own camera moves', (
    t,
  ) async {
    await home(t, () async {
      gps
        ..lat += .0005
        ..live.add(gps.position);
      await frames(t, 10);
      expect(button, findsNothing, reason: 'the GPS moved, not a finger');
      for (final at in [
        camera(north: .002),
        camera(zoom: 14),
        camera(bearing: 40),
        camera(),
      ]) {
        await report(t, at);
        await frames(t, 4);
        expect(button, findsNothing, reason: 'the app moved it to $at');
      }
    });
  });

  testWidgets('no button when the sheet moves the map', (t) async {
    await home(t, () async {
      final sheet = find.byKey(const ValueKey('home-sheet-surface'));
      final top = t.getRect(sheet).topLeft + const Offset(40, 12);
      final g = await t.startGesture(top);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, -30));
        await report(t, camera(north: -.0002 * (i + 1)));
      }
      await g.up();
      await frames(t, 20);
      expect(button, findsNothing);
    });
  });

  testWidgets('a glide a finger cut short leaves the button', (t) async {
    await home(t, () async {
      await drag(t, north: .004);
      await t.tap(button);
      await t.pump(const Duration(milliseconds: 60));
      final g = await t.startGesture(onMap);
      await frames(t, 20);
      await g.up();
      await frames(t, 20);
      expect(button, findsOneWidget);
    });
  });

  test('the other maps keep their own zoom', () {
    expect(recenterZoom, 13.8);
    expect(homeCityZoom, 11.7);
  });
}
