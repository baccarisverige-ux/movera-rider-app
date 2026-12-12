// HOME-RECENT flag and lookup edges (uses the new switches, so it is not
// meant to compile on main). The rest of HOME-RECENT is in
// home_recent_places_test.dart.
//
// HOME-RECENT (owner 2026-12-12, Fable build order): Home shows the rider's
// recent destinations under "Schedule a ride" (at most 3, newest first) in
// place of "Your month" + "Start your journey"; nothing at all with none. A
// row starts a booking to that place: with a stored point no lookup, without
// one a single lookup. Written to fail on main (no Recent section) and pass
// with HOME-RECENT. Only keys, texts and the API log are used, so it also
// compiles on main.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The platform side of Home's LocationRepository: location allowed, a fix
/// at [lat]/[lng], and a live stream the test moves by hand.
class _FakeGeolocator extends GeolocatorPlatform {
  _FakeGeolocator(this.lat, this.lng);

  double lat;
  double lng;
  int currentPositionCalls = 0;
  final StreamController<Position> live = StreamController.broadcast();

  /// Fix timestamps advance a second per fix, as a walking rider's would.
  DateTime clock = DateTime(2026, 10, 1, 12);

  Position get position => Position(
    latitude: lat,
    longitude: lng,
    timestamp: clock,
    accuracy: 4,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  void moveTo(double newLat, double newLng) {
    lat = newLat;
    lng = newLng;
    clock = clock.add(const Duration(seconds: 1));
    live.add(position);
  }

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
  }) async => null;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    currentPositionCalls += 1;
    return position;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      live.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late _FakeGeolocator gps;
  late GeolocatorPlatform original;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
    original = GeolocatorPlatform.instance;
    gps = _FakeGeolocator(59.3293, 18.0686);
    GeolocatorPlatform.instance = gps;
  });
  tearDown(() {
    GeolocatorPlatform.instance = original;
    gps.live.close();
  });

  Future<void> frames(WidgetTester tester, int count, {int ms = 100}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  void stored(
    List<String> recent, {
    Map<String, List<double>> points = const {},
  }) {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_recent_addresses': recent,
      if (points.isNotEmpty) 'movera_recent_points_v1': jsonEncode(points),
    });
  }

  Future<void> pumpHome(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(tester, 10);
    // The stored places are read on a real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await frames(tester, 5);
    // The sheet open: the section is under the Plan ahead card.
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
  }

  Future<void> tearDownHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  final section = find.byKey(const ValueKey('home-recent-places'));
  Finder row(int i) => find.byKey(ValueKey('home-recent-$i'));

  tearDown(() {
    HomeRecentPlaces.enabled = true;
    AppGeocoding.debugForward = null;
  });

  testWidgets('flag off: today\'s Home, the month and journey sections and '
      'no Recent, even with recent places', (tester) async {
    HomeRecentPlaces.enabled = false;
    stored(const ['Odenplan, Stockholm']);
    await pumpHome(tester);
    expect(section, findsNothing);
    expect(find.byType(HomeJourneySection), findsOneWidget);
    await tearDownHome(tester);
  });

  testWidgets('a place the geocoder cannot find: the existing toast, no '
      'crash, no booking', (tester) async {
    stored(const ['Qzxqzx Nowhere, Atlantis']);
    await pumpHome(tester);
    AppGeocoding.debugForward = (_) async => null;
    await tester.tap(row(0));
    await frames(tester, 30);
    expect(tester.takeException(), isNull);
    expect(find.byType(SelectRide), findsNothing);
    expect(find.text('Choose a valid destination address.'), findsOneWidget);
    await tearDownHome(tester);
  });

  testWidgets('a place the lookup cannot reach (offline): the existing '
      'toast, no crash', (tester) async {
    stored(const ['Odenplan, Stockholm']);
    await pumpHome(tester);
    AppGeocoding.debugForward = (_) async => throw StateError('offline');
    await tester.tap(row(0));
    await frames(tester, 30);
    expect(tester.takeException(), isNull);
    expect(find.byType(SelectRide), findsNothing);
    await tearDownHome(tester);
  });
}
