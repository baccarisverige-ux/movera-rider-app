// The white screen (owner's phone, 2026-12-23): a search just booked, its
// story over, then Adjust location: the screen's Stack became 0 x 0.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform, CameraMoveEvent, CameraIdleEvent;
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_in_car_note.dart';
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
    bool settleAfter = true,
    List<PayInCarSlide> story = const [],
  }) async {
    tester.view.physicalSize = size;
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
          etaMinutes: 4,
          tripMinutes: 12,
          story: story,
        ),
      ),
    );
    if (settleAfter) await settle(tester);
  }

  Set<Marker> markers(WidgetTester tester) =>
      tester.widget<GoogleMap>(find.byType(GoogleMap)).markers;

  Marker? marker(WidgetTester tester, String id) {
    if (find.byType(GoogleMap).evaluate().isEmpty) return null;
    for (final m in markers(tester)) {
      if (m.markerId.value == id) return m;
    }
    return null;
  }

  for (final booked in [true, false]) {
    testWidgets(
      '${booked ? 'a search just booked (its story is over)' : 'a restored search (no story)'}: '
      'after Adjust location the map still fills the screen',
      (tester) async {
        await pumpFinding(
          tester,
          location: _Location(null),
          editor: _Editor(),
          story: booked
              ? PayInCarNote.storyFor('cash', payMinor: 14900)
              : const [],
        );
        await settle(tester, 10);
        // Owner 2026-12-24: only "I understand" closes the big card.
        if (booked) {
          await tester.tap(
            find.byKey(const ValueKey('pay-in-car-note-continue')),
          );
        }
        await settle(tester, 80);
        expect(find.byKey(const ValueKey('pay-in-car-note')), findsNothing);
        expect(tester.getSize(find.byType(GoogleMap)), const Size(390, 844));
        marker(tester, 'pickup-adjust')!.onTap!();
        await settle(tester, 6);
        expect(tester.takeException(), isNull);
        // ignore: avoid_print
        print('MAP booked=$booked ${tester.getSize(find.byType(GoogleMap))}');
        expect(
          tester.getSize(find.byType(GoogleMap)),
          const Size(390, 844),
          reason: 'the map box is gone: only the pale background is left',
        );
        expect(
          tester.getRect(find.byKey(const ValueKey('pickup-edit-close'))).top,
          greaterThan(0),
        );
      },
    );
  }

  testWidgets('once the story is over touches reach the map\'s buttons and the '
      'sheet', (tester) async {
    await pumpFinding(
      tester,
      location: _Location(null),
      editor: _Editor(),
      story: PayInCarNote.storyFor('cash', payMinor: 14900),
    );
    await settle(tester, 10);
    await tester.tap(find.byKey(const ValueKey('pay-in-car-note-continue')));
    await settle(tester, 80);
    maps.sent.clear();
    // Drawn away from the pickup first, so the button has a way to go.
    maps
      ..emit(
        CameraMoveEvent(
          maps.createdIds.last,
          const CameraPosition(target: LatLng(59.3, 17.9), zoom: 11),
        ),
      )
      ..emit(CameraIdleEvent(maps.createdIds.last));
    await settle(tester, 1);
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await settle(tester, 40);
    expect(maps.sent, isNotEmpty);
    final state = tester.state(find.byType(FindingDrivers)) as dynamic;
    final finger = await tester.startGesture(const Offset(195, 800));
    await finger.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(state.debugSheetMoving, isTrue);
    await finger.up();
    await settle(tester, 6);
    // Nothing of the story lies over the map either.
    final hit = tester.hitTestOnBinding(const Offset(195, 300));
    final note = tester.renderObject(find.byType(PayInCarNote));
    expect(hit.path.map((e) => e.target), isNot(contains(note)));
  });
}
