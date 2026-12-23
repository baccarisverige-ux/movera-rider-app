// Owner decision 2026-12-08: the Google logo on Home's map sits just above
// the sheet (the lower edge of the visible map), at every stop, never in
// the middle of the map where a tap may hit it by mistake. The Maps SDK
// draws it in the bottom-left corner of the PADDED map, so the stand-in
// below marks that corner from the real CustomGoogleMap padding. The map
// itself must not move when the logo does (owner 2026-12-10): the padded
// centre (the camera) stays.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// The SDK's logo corner and the padded centre, from the real padding.
Widget _map(BuildContext context) {
  final map = context.widget as CustomGoogleMap;
  // Point 18: under a sheet the live padding is the one the map is told.
  final live = map.livePadding;
  if (live == null) return _padded(map.padding);
  return ValueListenableBuilder<EdgeInsets>(
    valueListenable: live,
    builder: (_, pad, _) => _padded(pad),
  );
}

Widget _padded(EdgeInsets pad) {
  return Stack(
    children: [
      const Positioned.fill(child: ColoredBox(color: Color(0xFFE9EEF1))),
      Positioned(
        left: pad.left,
        right: pad.right,
        top: pad.top,
        bottom: pad.bottom,
        child: const SizedBox.expand(key: ValueKey('padded-map')),
      ),
    ],
  );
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

  testWidgets('the logo corner is on the sheet top at LOW and at MIDDLE; '
      'the map centre does not move', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    CustomGoogleMap.debugStandIn = _map;
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
    t.view.viewPadding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await frames(40);
    final sheet = find.byKey(const ValueKey('home-sheet-surface'));
    final padded = find.byKey(const ValueKey('padded-map'));
    expect(padded, findsOneWidget);

    // LOW (flung down, as the rider does).
    final start = t.getRect(sheet);
    await t.flingFrom(
      Offset(start.left + 30, start.top + 12),
      const Offset(0, 80),
      2000,
    );
    await frames(15);
    final lowSheet = t.getRect(sheet).top;
    final low = t.getRect(padded);
    expect(
      low.bottom,
      closeTo(lowSheet - LogoOverSheet.under, 1.0),
      reason: 'logo on the sheet',
    );

    // MIDDLE.
    final r = t.getRect(sheet);
    await t.flingFrom(
      Offset(r.left + 30, r.top + 12),
      const Offset(0, -120),
      800,
    );
    await frames(15);
    final midSheet = t.getRect(sheet).top;
    expect(midSheet, lessThan(lowSheet - 50), reason: 'the sheet rose');
    final mid = t.getRect(padded);
    expect(
      mid.bottom,
      closeTo(midSheet - LogoOverSheet.under, 1.0),
      reason: 'logo on the sheet',
    );

    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  });

  testWidgets(
    'at LOW the camera centre is where it was before the logo moved',
    (t) async {
      Future<Offset> centreAtLow(bool logo) async {
        Home.logoAboveSheet = logo;
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        CustomGoogleMap.debugStandIn = _map;
        t.view.physicalSize = const Size(390 * 2, 844 * 2);
        t.view.devicePixelRatio = 2;
        t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
        t.view.viewPadding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
        LocationRepository.debugForgetSessionFix();
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: Home(key: ValueKey(logo)),
            ),
          ),
        );
        for (var i = 0; i < 40; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        // At LOW, where the logo moves the most.
        final sheet = find.byKey(const ValueKey('home-sheet-surface'));
        final r = t.getRect(sheet);
        await t.flingFrom(
          Offset(r.left + 30, r.top + 12),
          const Offset(0, 80),
          2000,
        );
        for (var i = 0; i < 15; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final centre = t
            .getRect(find.byKey(const ValueKey('padded-map')))
            .center;
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 30));
        return centre;
      }

      try {
        final before = await centreAtLow(false);
        final after = await centreAtLow(true);
        expect(after.dy, closeTo(before.dy, 1.0));
      } finally {
        Home.logoAboveSheet = true;
        t.view.reset();
        debugDefaultTargetPlatformOverride = null;
        CustomGoogleMap.debugStandIn = null;
      }
    },
  );
}
