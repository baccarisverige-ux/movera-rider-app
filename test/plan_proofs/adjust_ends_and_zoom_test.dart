// Adjust location while a driver is searched (owner's phone, 2026-12-23): the
// search ended under it and it stayed; the map could be zoomed out past its
// grey box; a move of the search still running landed after its own.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform, CameraMoveEvent, CameraIdleEvent;
import 'package:movera_rider/core/observability/trace_log.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/map_zoom_limit.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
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
  Future<String?> addressAt(GeoPoint point) async {
    asked.add(point);
    return answer == null ? 'Sveavägen 46' : answer!(point);
  }

  /// The address lookup of a test (null: always the same street at once).
  Future<String?> Function(GeoPoint point)? answer;
  final names = <String>[];

  /// The points whose address was asked for (it is the one shown).
  final asked = <GeoPoint>[];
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
    names.add(address);
    return RouteChangeController.adoptMovedPickup(ride, address, point);
  }

  @override
  Future<RoutePickerMapPick?> search(BuildContext c, RideSnapshot r) async =>
      pick;

  /// What the address search gives back.
  RoutePickerMapPick? pick;
}

/// Writes down where the app sends the camera.
class _Maps extends FakeMapsPlatform {
  final sent = <Object?>[];
  @override
  Future<void> animateCamera(CameraUpdate update, {required int mapId}) async =>
      sent.add(update.toJson());

  @override
  Future<void> moveCamera(CameraUpdate update, {required int mapId}) async =>
      sent.add(update.toJson());

  /// The last target asked for (a new target, with or without a zoom).
  LatLng get target {
    final json = sent.last! as List<Object?>;
    return LatLng.fromJson(json[1])!;
  }
}

const _pickup = LatLng(59.1955, 17.6165);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previous;
  late _Maps maps;
  late MockRideRealtime live;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    previous = GoogleMapsFlutterPlatform.instance;
    maps = _Maps();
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

  /// The screen's size (a test may change it).
  final screen = ValueNotifier(const Size(390, 844));

  Future<void> pumpFinding(
    WidgetTester tester, {
    required SearchingRiderLocation location,
    SearchingPickupEditor? editor,
    bool reduceMotion = false,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ApiClient(client: InProcessMockClient());
    final realtime = live = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ValueListenableBuilder<Size>(
        valueListenable: screen..value = size,
        builder: (_, now, child) => MediaQuery(
          data: MediaQueryData(size: now, disableAnimations: reduceMotion),
          child: child!,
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

  void moveCamera(LatLng target, double zoom) {
    final id = maps.createdIds.last;
    maps
      ..emit(CameraMoveEvent(id, CameraPosition(target: target, zoom: zoom)))
      ..emit(CameraIdleEvent(id));
  }

  final card = find.byKey(const ValueKey('pickup-edit-card'));

  testWidgets('RED 1: the search ends (no driver) while the pickup is '
      'changed: the change-pickup card and pin go away', (tester) async {
    await pumpFinding(tester, location: _Location(null), editor: _Editor());
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 4);
    expect(card, findsOneWidget);
    live.emit(RideStatus.noDriverFound);
    await settle(tester, 8);
    expect(tester.takeException(), isNull);
    expect(
      card,
      findsNothing,
      reason: 'the search is over: nothing to change any more',
    );
  });

  testWidgets('RED 2: while the pickup is changed the map cannot be zoomed '
      'out past the grey box around the free circle', (tester) async {
    await pumpFinding(tester, location: _Location(null), editor: _Editor());
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 4);
    final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
    final box = map.polygons.single.points;
    final degrees =
        box.map((p) => p.longitude).reduce(math.max) -
        box.map((p) => p.longitude).reduce(math.min);
    // The zoom at which the grey box is as wide as the screen.
    final edge = math.log(390 * 360 / (256 * degrees)) / math.ln2;
    // ignore: avoid_print
    print(
      'ZOOM min=${map.minMaxZoomPreference.minZoom} app=$kMapMinZoom '
      'box=$degrees deg, its edges show under zoom ${edge.toStringAsFixed(2)}',
    );
    expect(map.minMaxZoomPreference.minZoom, greaterThanOrEqualTo(edge));
  });

  testWidgets('far out (zoom 4.5), a place with no road, fast taps, close and '
      'open again: no error', (tester) async {
    final editor = _Editor()..answer = (_) async => null;
    await pumpFinding(tester, location: _Location(null), editor: editor);
    for (var round = 0; round < 6; round++) {
      marker(tester, 'pickup-adjust')!.onTap!();
      marker(tester, 'pickup-adjust')?.onTap!();
      await settle(tester, 1);
      for (final z in [16.0, 9.0, 4.5, 4.5, 12.0]) {
        moveCamera(LatLng(59.19 + round, 17.61 - z), z);
        await settle(tester, 1);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('pickup-edit-close')));
      await settle(tester, 1);
      expect(card, findsNothing);
    }
    expect(tester.takeException(), isNull);
    await settle(tester, 40);
  });

  testWidgets('the search\'s own move still runs as Adjust opens: its last '
      'step never comes after the move of Adjust', (tester) async {
    await pumpFinding(tester, location: _Location(null), editor: _Editor());
    final box = tester.widget<GoogleMap>(find.byType(GoogleMap));
    expect(box.minMaxZoomPreference.minZoom, kMapMinZoom);
    moveCamera(const LatLng(59.3, 17.9), 11);
    await tester.pump();
    maps.sent.clear();
    // The round button of the search sets one of its eased moves going.
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump(const Duration(milliseconds: 40));
    expect(maps.sent, isNotEmpty);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 10);
    final last = maps.sent.last! as List<Object?>;
    expect(last.first, 'newLatLngZoom');
    expect(last[2], 16);
  });

  testWidgets('the rider\'s mark stands still while the pickup is changed and '
      'goes on after', (tester) async {
    await pumpFinding(
      tester,
      location: _Location(const GeoPoint(59.1950, 17.6150)),
      editor: _Editor(),
    );
    // The pictures of the movement are drawn first.
    for (var i = 0; i < 60 && marker(tester, 'rider-wave') == null; i++) {
      await settle(tester, 1);
    }
    Future<bool> moves() async {
      final before = marker(tester, 'rider-wave')?.icon;
      expect(before, isNotNull);
      await settle(tester, 3);
      return !identical(before, marker(tester, 'rider-wave')?.icon);
    }

    expect(await moves(), isTrue);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 6);
    expect(await moves(), isFalse);
    await tester.tap(find.byKey(const ValueKey('pickup-edit-close')));
    await settle(tester, 6);
    expect(await moves(), isTrue);
  });

  testWidgets('a finger on the sheet as Adjust opens: the sheet is not taken '
      'for moving for ever', (tester) async {
    await pumpFinding(tester, location: _Location(null), editor: _Editor());
    final state = tester.state(find.byType(FindingDrivers)) as dynamic;
    final finger = await tester.startGesture(const Offset(195, 800));
    await finger.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(state.debugSheetMoving, isTrue);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 2);
    expect(state.debugSheetMoving, isFalse);
    await finger.up();
    await settle(tester, 4);
  });

  testWidgets('open, close, confirm and the end of the search are in the log, '
      'without a place', (tester) async {
    final before = TraceLog.instance;
    addTearDown(() => TraceLog.instance = before);
    final said = <String>[];
    TraceLog.instance = _Said(said);
    await pumpFinding(tester, location: _Location(null), editor: _Editor());
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 4);
    await tester.tap(find.byKey(const ValueKey('pickup-edit-close')));
    await settle(tester, 4);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 4);
    await tester.tap(find.byKey(const ValueKey('pickup-edit-confirm')));
    await settle(tester, 6);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 4);
    live.emit(RideStatus.noDriverFound);
    await settle(tester, 12);
    expect(said, [
      'pickup_edit.open',
      'pickup_edit.close',
      'pickup_edit.open',
      'pickup_edit.confirm',
      'pickup_edit.open',
      'pickup_edit.ended_by_search',
    ]);
  });
}

class _Said extends TraceLog {
  _Said(this.said);
  final List<String> said;
  @override
  void action(String name) {
    if (name.startsWith('pickup_edit')) said.add(name);
  }
}
