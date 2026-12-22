import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

class _Location extends SearchingRiderLocation {
  _Location(this.fix);
  GeoPoint? fix;
  GeoPoint? afterRequest;
  int requests = 0;
  @override
  Future<GeoPoint?> current() async => fix;
  @override
  Future<GeoPoint?> request() async {
    requests++;
    fix = afterRequest;
    return fix;
  }
}

class _Editor extends SearchingPickupEditor {
  final applied = <({GeoPoint point, RouteChangeQuote? quote})>[];
  RouteChangeQuote? priced;
  @override
  Future<String?> addressAt(GeoPoint point) async => 'Sveavägen 46';
  @override
  Future<RouteChangeQuote?> quote(
    RideSnapshot ride,
    String address,
    GeoPoint point,
  ) async => priced;
  @override
  Future<RideSnapshot?> apply(
    BuildContext context,
    RideSnapshot ride,
    String address,
    GeoPoint point,
    RouteChangeQuote? quote,
  ) async {
    applied.add((point: point, quote: quote));
    return RouteChangeController.adoptMovedPickup(ride, address, point);
  }

  @override
  Future<RoutePickerMapPick?> search(BuildContext c, RideSnapshot r) async =>
      null;
}

const _pickup = LatLng(59.1955, 17.6165);

/// Plan job 16, rider (owner 2026-12-22): the round flat pin on the search
/// map, blue when the rider shares the location, grey when not, and the
/// "Adjust location" pill.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previous;
  late FakeMapsPlatform maps;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    previous = GoogleMapsFlutterPlatform.instance;
    maps = FakeMapsPlatform();
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = false;
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  Future<void> settle(WidgetTester tester, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpFinding(
    WidgetTester tester, {
    required SearchingRiderLocation location,
    SearchingPickupEditor? editor,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ApiClient(client: InProcessMockClient());
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          disableAnimations: reduceMotion,
        ),
        child: ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, __) => MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(body: Text('home')),
          ),
        ),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.findingDriver),
        builder: (_) => FindingDrivers(
          pickupAddress: 'Klockarvägen, Bårsta',
          destinationAddress: 'Södertälje centrum',
          pickupPosition: _pickup,
          destinationPosition: const LatLng(59.2000, 17.6300),
          rideType: 'Movera',
          price: 149,
          paymentMethod: 'Cash',
          realtime: realtime,
          controller: controller,
          riderLocation: location,
          pickupEditor: editor,
        ),
      ),
    );
    await settle(tester);
  }

  Set<Marker> markers(WidgetTester tester) =>
      tester.widget<GoogleMap>(find.byType(GoogleMap)).markers;

  Marker? marker(WidgetTester tester, String id) {
    for (final m in markers(tester)) {
      if (m.markerId.value == id) return m;
    }
    return null;
  }

  Future<(int, int, int, int)> pixel(
    WidgetTester tester,
    Marker m,
    double dx,
    double dy,
  ) async {
    final bytes = ((m.icon as BytesMapBitmap)).byteData;
    late (int, int, int, int) color;
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      final data = (await image.toByteData())!;
      final x = image.width ~/ 2 + (dx * 3).round();
      final y = image.height ~/ 2 + (dy * 3).round();
      final at = (y * image.width + x) * 4;
      color = (
        data.getUint8(at),
        data.getUint8(at + 1),
        data.getUint8(at + 2),
        data.getUint8(at + 3),
      );
      image.dispose();
    });
    return color;
  }

  for (final (name, fix, id, r, g, b) in [
    (
      'shares the location: blue #2F4FE0',
      const GeoPoint(59.1950, 17.6150),
      'rider-known',
      0x2F,
      0x4F,
      0xE0,
    ),
    (
      'does not share it: grey #C3C7CE',
      null,
      'rider-unknown',
      0xC3,
      0xC7,
      0xCE,
    ),
  ]) {
    testWidgets('$name, white person, white ring, no pale circle', (
      tester,
    ) async {
      await pumpFinding(tester, location: _Location(fix), reduceMotion: true);
      final pin = marker(tester, id)!;
      // Beside the person, on the disc.
      expect(await pixel(tester, pin, 12, 0), (r, g, b, 255));
      expect(await pixel(tester, pin, 0, -4), (255, 255, 255, 255));
      expect(await pixel(tester, pin, 0, 5), (255, 255, 255, 255));
      // The ring: 38 pt with it.
      expect((await pixel(tester, pin, -18, 0)).$1, 255);
      // Outside: nothing (it was a pale circle of 60 pt).
      expect((await pixel(tester, pin, -28, 0)).$4, 0);
      expect(marker(tester, 'rider-wave'), isNull);
      final icon = pin.icon;
      await settle(tester, 8);
      expect(marker(tester, id)!.icon, same(icon), reason: 'reduced motion');
    });

    testWidgets('$name: the ring blinks and a wave moves under it', (
      tester,
    ) async {
      await pumpFinding(tester, location: _Location(fix));
      await settle(tester, 40);
      final waves = <BitmapDescriptor>{};
      final pins = <BitmapDescriptor>{};
      for (var i = 0; i < 24; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        final wave = marker(tester, 'rider-wave')!;
        final pin = marker(tester, id)!;
        expect(wave.zIndexInt, lessThan(pin.zIndexInt));
        expect(wave.position, pin.position);
        waves.add(wave.icon);
        pins.add(pin.icon);
      }
      expect(waves, hasLength(12));
      expect(pins, hasLength(10));
      // Very light, and at most 56 pt wide.
      final (_, _, _, inside) = await pixel(tester, _of(waves.first), -20.5, 0);
      expect(inside, inInclusiveRange(1, 110));
      for (final icon in waves) {
        expect((await pixel(tester, _of(icon), -29, 0)).$4, 0);
      }
    });
  }

  for (final (lang, words) in [
    ('en', 'Adjust location'),
    ('sv', 'Justera plats'),
    ('fr', 'Ajuster la position'),
  ]) {
    testWidgets('$lang: "$words", white pill, blue sign, no lock', (
      tester,
    ) async {
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      expect(L10n.current.fdAdjustPill, words);
      await pumpFinding(tester, location: _Location(null), editor: _Editor());
      final pill = marker(tester, 'pickup-adjust')!;
      final width = (pill.icon as BytesMapBitmap).width!;
      // Left of the middle: the sign's blue, then the white of the pill.
      final sign = 24 + 14 - width / 2;
      expect(await pixel(tester, pill, sign - 4, -1.5), (
        0x2F,
        0x4F,
        0xE0,
        255,
      ));
      expect(await pixel(tester, pill, sign, 11), (255, 255, 255, 255));
      // A tap does what it did.
      pill.onTap!();
      await settle(tester, 6);
      expect(find.byKey(const ValueKey('pickup-edit-card')), findsOneWidget);
    });
  }
}

Marker _of(BitmapDescriptor icon) =>
    Marker(markerId: const MarkerId('x'), icon: icon);
