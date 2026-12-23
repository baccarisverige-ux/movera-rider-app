// Point 18: Home's logo goes with the sheet in every frame, and nothing
// else happens in a slide: no camera command, no address lookup, no change
// of the size the camera sums use, nothing after the sheet stands still.
// The map here is a stand-in that writes down what the app sends.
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
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/maps/sheet_map_rule.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_map_layer.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

class _Gps extends GeolocatorPlatform {
  final live = StreamController<Position>.broadcast();
  Position get position => Position(
    latitude: 59.3293,
    longitude: 18.0686,
    timestamp: DateTime(2026, 12, 15, 12),
    accuracy: 4,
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
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => position;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      live.stream;
}

/// Writes down every padding and every camera command, and answers a new
/// padding with a camera report, as a phone's map may do.
class _Maps extends FakeMapsPlatform {
  final List<EdgeInsets> paddings = [];
  int camera = 0;
  void _command(CameraUpdate update) {
    camera++;
    last = update.toJson();
  }

  Object? last;
  // As the app left it: with the tilt of its zoom.
  static final pose = CameraPosition(
    target: const LatLng(59.3293, 18.0686),
    zoom: 13.8,
    tilt: tiltForZoom(13.8),
  );

  @override
  Future<void> updateMapConfiguration(
    MapConfiguration update, {
    required int mapId,
  }) async {
    final padding = update.padding;
    if (padding == null) return;
    paddings.add(padding);
    emit(CameraMoveEvent(mapId, pose));
    emit(CameraIdleEvent(mapId));
  }

  @override
  Future<void> moveCamera(CameraUpdate update, {required int mapId}) async =>
      _command(update);

  @override
  Future<void> animateCamera(CameraUpdate update, {required int mapId}) async =>
      _command(update);

  @override
  Stream<CameraMoveEvent> onCameraMove({required int mapId}) =>
      _on<CameraMoveEvent>(mapId);

  @override
  Stream<CameraIdleEvent> onCameraIdle({required int mapId}) =>
      _on<CameraIdleEvent>(mapId);

  final StreamController<MapEvent<Object?>> _own =
      StreamController<MapEvent<Object?>>.broadcast();
  @override
  void emit(MapEvent<Object?> event) => _own.add(event);
  Stream<T> _on<T extends MapEvent<Object?>>(int mapId) =>
      _own.stream.where((e) => e is T && e.mapId == mapId).cast<T>();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GeolocatorPlatform original;
  setUp(() {
    LocationRepository.debugForgetSessionFix();
    original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Gps();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  test('the map rule: its own share, eased into the sheet speed, then the '
      'same speed; the padded map keeps its least room', () {
    for (final share in [0.0, 1 / 3]) {
      for (final room in [320.0, 130.0, 60.0, 20.0]) {
        var last = 0.0;
        for (var rise = 0.0; rise <= room + 200; rise += 0.5) {
          final lift = SheetMapRule.lift(rise, room: room, share: share);
          final step = (lift - last) * 2;
          if (rise > 0) {
            expect(step, inInclusiveRange(share - 1e-6, 1 + 1e-6));
          }
          last = lift;
          expect(
            room - 2 * (rise - lift),
            greaterThanOrEqualTo(
              (room < SheetMapRule.minRoom ? room : SheetMapRule.minRoom) -
                  1e-6,
            ),
            reason: 'room $room share $share rise $rise',
          );
        }
      }
    }
    // Below the stop: the same share of the way.
    expect(SheetMapRule.lift(-30, room: 320, share: 1 / 3), closeTo(-10, 1e-9));
  });

  testWidgets('a slide sends only paddings, equal top and bottom, at most '
      'one a frame, none at rest; no camera command, no address lookup', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final previous = GoogleMapsFlutterPlatform.instance;
    final maps = _Maps();
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = false;
    final calls = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) calls.add(message);
    };
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
    t.view.viewPadding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
    addTearDown(t.view.reset);
    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final sheet = find.byKey(const ValueKey('home-sheet-surface'));
      final map = AppScope.instance.maps.controller;
      expect(map, isNotNull, reason: 'the stand-in map is there');
      Size? size;

      const step = Duration(microseconds: 16667);
      Future<int> slide(double by) async {
        final from = t.getRect(sheet);
        final g = await t.startGesture(Offset(from.left + 30, from.top + 12));
        var most = 0;
        Future<void> frame() async {
          final before = maps.paddings.length;
          await t.pump(step);
          most = maps.paddings.length - before > most
              ? maps.paddings.length - before
              : most;
          // MIDDLE is measured again by up to 1.2 pt for a few frames (as
          // before this job); a slide itself changes nothing.
          final height = mapViewOf(map!).size!.height;
          expect(
            height,
            closeTo(size?.height ?? height, 1.5),
            reason: 'the sums keep their size',
          );
        }

        for (var i = 0; i < 12; i++) {
          await g.moveBy(Offset(0, by / 12), timeStamp: step * (i + 1));
          await frame();
        }
        await g.up(timeStamp: step * 13);
        for (var i = 0; i < 40; i++) {
          await frame();
        }
        expect((t.getRect(sheet).top - from.top).abs(), greaterThan(50));
        return most;
      }

      // To LOW, wherever Home opened.
      if (t.getRect(sheet).top < 600) await slide(120);
      await t.pump(const Duration(seconds: 1));

      // A lookup is written down when it is answered: the stand-in server
      // needs real time for that.
      Future<void> answers() async {
        for (var i = 0; i < 5; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await t.pump(const Duration(milliseconds: 400));
        }
      }

      // Home's own first lookup (where the rider is) is over before.
      await answers();
      // A promotion's card shows itself once, and the logo makes room for it
      // (its own test): it is tucked again before the sheet is measured.
      final card = t.state<PromoTabState>(find.byType(PromoTab));
      for (var i = 0; i < 50; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(card.openness, 0);
      // Home measures its stops again in its first slide: from here on.
      size = mapViewOf(map!).size;
      expect(size, isNotNull);
      for (final by in <double>[-120, -160, 160, 120]) {
        maps
          ..paddings.clear()
          ..camera = 0
          ..last = null;
        calls.clear();
        final redraws = HomeMapLayer.debugRedrawRequests;
        final most = await slide(by);
        expect(maps.paddings.length, greaterThan(10), reason: 'in the slide');
        expect(most, 1, reason: 'one padding a frame');
        for (var i = 1; i < maps.paddings.length; i++) {
          final a = maps.paddings[i - 1];
          final b = maps.paddings[i];
          expect(b.top - a.top, closeTo(b.bottom - a.bottom, 1));
          expect(b, isNot(a), reason: 'only a real change');
        }
        maps.paddings.clear();
        for (var i = 0; i < 60; i++) {
          await t.pump(step);
        }
        expect(maps.paddings, isEmpty, reason: 'nothing moves at rest');
        // Home's own redraw (as before this job: MIDDLE measured again made
        // the map's box about 1 pt taller) sends the camera the map already
        // has. Nothing else may.
        expect(
          maps.camera,
          HomeMapLayer.debugRedrawRequests - redraws,
          reason: 'no camera command: ${maps.last}',
        );
        if (maps.camera > 0) {
          expect(
            maps.last.toString(),
            CameraUpdate.newCameraPosition(_Maps.pose).toJson().toString(),
          );
        }
        await answers();
        expect(
          calls.where((c) => c.toLowerCase().contains('geocode')),
          isEmpty,
          reason: 'no address lookup in $by',
        );
      }
      // The net is real: this lookup is seen.
      calls.clear();
      await t.runAsync(
        () => AppScope.instance.geocoding.forward('Kungsgatan 1'),
      );
      expect(
        calls.where((c) => c.toLowerCase().contains('geocode')),
        isNotEmpty,
      );
    } finally {
      debugPrint = print;
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 30));
      debugDefaultTargetPlatformOverride = null;
      CustomGoogleMap.debugWaitForMaps = null;
      GoogleMapsFlutterPlatform.instance = previous;
    }
  });
}
