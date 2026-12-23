// The place under the drawn pin must be the place that is saved and whose
// address is shown (owner's safety: the driver goes there). "Change pickup"
// while a driver is searched. Measured on the real screen, in metres.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform, CameraMoveEvent, CameraIdleEvent;
import 'package:movera_rider/features/finding_driver/presentation/pickup_edit_card.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_drawings.dart'
    show SetPickupLabel;
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart'
    show PickupPin;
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

  /// The ground under the tip of the pin as it is drawn: the map shows
  /// [target] in the middle of its box, north is up.
  GeoPoint underPin(WidgetTester tester, LatLng target, double zoom) {
    final map = tester.getRect(find.byType(GoogleMap));
    // The pin of Set pickup stands on the middle of its round foot (8 wide);
    // still up to 14 in the air while it drops: the place is under it.
    final up = tester.widget<PickupPin>(find.byType(PickupPin)).lift.value;
    final foot = tester.getCenter(
      find.descendant(
        of: find.byKey(const ValueKey('pickup-edit-pin')),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.constraints?.maxWidth == 8,
        ),
      ),
    );
    final tip = foot + Offset(0, 14 * up);
    final world = 256 * math.pow(2, zoom);
    double y(double lat) {
      final r = lat * math.pi / 180;
      return (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2;
    }

    final at = y(target.latitude) + (tip.dy - map.center.dy) / world;
    final n = math.pi * (1 - 2 * at);
    return GeoPoint(
      math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi,
      target.longitude + (tip.dx - map.center.dx) / world * 360,
    );
  }

  double metres(GeoPoint a, GeoPoint b) => GeoDistance.metersBetween(
    a.latitude,
    a.longitude,
    b.latitude,
    b.longitude,
  );

  testWidgets('when the app moves the map (opening, my location, search) '
      'the pin stands on the place', (tester) async {
    const fix = GeoPoint(59.1950, 17.6150);
    const found = GeoPoint(59.1958, 17.6175);
    final editor = _Editor()
      ..pick = const RoutePickerMapPick(address: 'Storgatan 1', point: found);
    await pumpFinding(tester, location: _Location(fix), editor: editor);
    marker(tester, 'pickup-adjust')!.onTap!();
    await settle(tester, 6);
    double off(double lat, double lng) =>
        metres(underPin(tester, maps.target, 16), GeoPoint(lat, lng));
    expect(off(_pickup.latitude, _pickup.longitude), lessThan(3));
    await tester.tap(find.byKey(const ValueKey('pickup-edit-my-location')));
    await settle(tester, 2);
    expect(off(fix.latitude, fix.longitude), lessThan(3));
    tester.widget<PickupEditCard>(find.byType(PickupEditCard)).onSearch();
    await settle(tester, 6);
    expect(off(found.latitude, found.longitude), lessThan(3));
    // Confirmed without another touch: the place that was found.
    await tester.tap(find.byKey(const ValueKey('pickup-edit-confirm')));
    await settle(tester, 6);
    expect(metres(editor.applied.single.point, found), lessThan(3));
  });

  group('Confirm while the map still moves', () {
    const there = LatLng(59.1960, 17.6170);
    final confirm = find.byKey(const ValueKey('pickup-edit-confirm'));
    String shown(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('pickup-edit-address')))
        .data!;

    void drag(LatLng target) => maps.emit(
      CameraMoveEvent(
        maps.createdIds.last,
        CameraPosition(target: target, zoom: 16),
      ),
    );
    void rest() => maps.emit(CameraIdleEvent(maps.createdIds.last));

    testWidgets('nothing is sent; once it rests and the address is there, '
        'point and address are of the same place', (tester) async {
      final answers = <Completer<String?>>[];
      final editor = _Editor()
        ..answer = (_) {
          answers.add(Completer<String?>());
          return answers.last.future;
        };
      await pumpFinding(tester, location: _Location(null), editor: editor);
      marker(tester, 'pickup-adjust')!.onTap!();
      await settle(tester, 4);
      drag(there);
      await settle(tester, 2);
      await tester.tap(confirm, warnIfMissed: false);
      await settle(tester, 2);
      expect(editor.applied, isEmpty, reason: 'the map still moves');
      expect(
        find.descendant(
          of: confirm,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
        reason: 'the button waits',
      );
      rest();
      await settle(tester, 2);
      await tester.tap(confirm, warnIfMissed: false);
      await settle(tester, 2);
      expect(editor.applied, isEmpty, reason: 'its address is not there yet');
      answers.last.complete('Storgatan 7');
      await settle(tester, 2);
      expect(shown(tester), 'Storgatan 7');
      final under = underPin(tester, there, 16);
      await tester.tap(confirm);
      await settle(tester, 4);
      expect(metres(editor.applied.single.point, under), lessThan(3));
      expect(metres(editor.asked.last, under), lessThan(3));
      expect(editor.names.single, 'Storgatan 7');
      await settle(tester, 10);
    });

    testWidgets('an answer for an older place is never used', (tester) async {
      final answers = <Completer<String?>>[];
      final editor = _Editor()
        ..answer = (_) {
          answers.add(Completer<String?>());
          return answers.last.future;
        };
      await pumpFinding(tester, location: _Location(null), editor: editor);
      marker(tester, 'pickup-adjust')!.onTap!();
      await settle(tester, 4);
      drag(there);
      rest();
      await settle(tester, 2);
      final old = answers.last;
      drag(const LatLng(59.1957, 17.6163));
      await settle(tester, 1);
      old.complete('Old street 1');
      await settle(tester, 2);
      expect(shown(tester), isNot('Old street 1'));
      await tester.tap(confirm, warnIfMissed: false);
      await settle(tester, 2);
      expect(editor.applied, isEmpty);
    });

    for (final (how, answer) in <(String, Future<String?> Function())>[
      ('has no answer', () async => null),
      ('never comes back', () => Completer<String?>().future),
    ]) {
      testWidgets('the address lookup $how: the rider can confirm, never '
          'with the address of another place', (tester) async {
        final editor = _Editor();
        await pumpFinding(tester, location: _Location(null), editor: editor);
        marker(tester, 'pickup-adjust')!.onTap!();
        await settle(tester, 4);
        moveCamera(const LatLng(59.1957, 17.6163), 16);
        await settle(tester, 3);
        expect(shown(tester), 'Sveavägen 46');
        editor.answer = (_) => answer();
        moveCamera(there, 16);
        // Bounded, as on Set pickup.
        await settle(tester, 35);
        expect(shown(tester), isNot('Sveavägen 46'));
        final under = underPin(tester, there, 16);
        await tester.tap(confirm);
        await settle(tester, 4);
        expect(metres(editor.applied.single.point, under), lessThan(3));
        expect(editor.names.single, isNot('Sveavägen 46'));
        expect(editor.names.single, isNotEmpty);
        await settle(tester, 10);
      });
    }

    testWidgets('the screen changes its height: the pin stays on the place', (
      tester,
    ) async {
      final editor = _Editor();
      await pumpFinding(tester, location: _Location(null), editor: editor);
      marker(tester, 'pickup-adjust')!.onTap!();
      await settle(tester, 4);
      moveCamera(there, 16);
      await settle(tester, 4);
      final place = underPin(tester, there, 16);
      maps.sent.clear();
      tester.view.physicalSize = const Size(390, 700);
      screen.value = const Size(390, 700);
      await settle(tester, 4);
      expect(metres(underPin(tester, maps.target, 16), place), lessThan(3));
    });
  });

  group('owner 2026-12-23: Adjust location', () {
    const place = LatLng(59.1960, 17.6170);
    MinMaxZoomPreference limits(WidgetTester tester) =>
        tester.widget<GoogleMap>(find.byType(GoogleMap)).minMaxZoomPreference;
    final myLocation = find.byKey(const ValueKey('pickup-edit-my-location'));

    testWidgets('no zooming out past the free circle, only while adjusting '
        'and not during the opening move', (tester) async {
      await pumpFinding(tester, location: _Location(null), editor: _Editor());
      expect(limits(tester).minZoom, 4.5);
      marker(tester, 'pickup-adjust')!.onTap!();
      await tester.pump(const Duration(milliseconds: 100));
      expect(limits(tester).minZoom, 4.5, reason: 'the map still comes');
      moveCamera(place, 16);
      await settle(tester, 2);
      expect(limits(tester).minZoom, inInclusiveRange(13, 15.5));
      maps.sent.clear();
      await tester.tap(find.byKey(const ValueKey('pickup-edit-close')));
      await settle(tester, 8);
      expect(limits(tester).minZoom, 4.5);
      // Back to the search's own view, never closer than 14.5.
      expect(maps.sent, isNotEmpty);
      final last = CameraPosition.fromMap(
        (maps.sent.last! as List<Object?>)[1],
      );
      expect(last!.zoom, 14.5);
    });

    for (final (from, to) in [(14.0, 16.0), (17.5, 17.5)]) {
      testWidgets('the round button from zoom $from: the own place at $to, '
          'in one move', (tester) async {
        const fix = GeoPoint(59.1950, 17.6150);
        await pumpFinding(tester, location: _Location(fix), editor: _Editor());
        marker(tester, 'pickup-adjust')!.onTap!();
        await settle(tester, 4);
        moveCamera(place, from);
        await settle(tester, 4);
        maps.sent.clear();
        await tester.tap(myLocation);
        await settle(tester, 2);
        final move = maps.sent.single! as List<Object?>;
        expect(move.first, 'newLatLngZoom');
        expect(move[2], to);
        expect(metres(underPin(tester, maps.target, to), fix), lessThan(3));
      });
    }

    testWidgets('the very pin and label of Set pickup: lifted while the map '
        'moves, the label only when it rests', (tester) async {
      await pumpFinding(tester, location: _Location(null), editor: _Editor());
      marker(tester, 'pickup-adjust')!.onTap!();
      await settle(tester, 4);
      moveCamera(place, 16);
      await settle(tester, 10);
      final pin = find.byType(PickupPin);
      final label = find.byType(SetPickupLabel);
      expect(tester.widget<PickupPin>(pin).color, Colors.black);
      expect(tester.widget<PickupPin>(pin).lift.value, 0);
      expect(find.text('Pickup at Sveavägen 46'), findsOneWidget);
      expect(
        tester.getRect(pin).top - tester.getRect(label).bottom,
        closeTo(SetPickupLabel.overPin, .01),
      );
      maps.emit(
        CameraMoveEvent(
          maps.createdIds.last,
          const CameraPosition(target: LatLng(59.1957, 17.6163), zoom: 16),
        ),
      );
      await settle(tester, 4);
      expect(tester.widget<PickupPin>(pin).lift.value, 1);
      expect(label, findsNothing);
      maps.emit(CameraIdleEvent(maps.createdIds.last));
      await settle(tester, 10);
      expect(tester.widget<PickupPin>(pin).lift.value, 0);
      expect(label, findsOneWidget);
    });
  });

  const here = LatLng(59.1960, 17.6170);
  const pan = LatLng(59.1957, 17.6163);
  const far = LatLng(59.2100, 17.6165);
  for (final size in const [Size(320, 568), Size(390, 844), Size(402, 874)]) {
    for (final zoom in [16.0, 17.5]) {
      for (final (name, target) in [
        ('small card', here),
        ('after a second pan', pan),
        ('higher card with a new price', far),
      ]) {
        testWidgets('saved point = under the pin: ${size.width.round()}x'
            '${size.height.round()}, zoom $zoom, $name', (tester) async {
          final editor = _Editor()
            ..priced = const RouteChangeQuote(
              pickupAddress: 'Sveavägen 52',
              pickupPoint: GeoPoint(59.2100, 17.6165),
              destinationAddress: 'Södertälje centrum',
              destinationPoint: GeoPoint(59.2, 17.63),
              stops: [],
              oldPriceKr: 149,
              newPriceKr: 165,
              currency: 'SEK',
            );
          await pumpFinding(
            tester,
            location: _Location(null),
            editor: editor,
            size: size,
          );
          marker(tester, 'pickup-adjust')!.onTap!();
          await settle(tester, 6);
          if (target != here) {
            moveCamera(here, zoom);
            await settle(tester, 4);
          }
          moveCamera(target, zoom);
          await settle(tester, 6);
          final under = underPin(tester, target, zoom);
          final shown = editor.asked.last;
          await tester.tap(find.byKey(const ValueKey('pickup-edit-confirm')));
          await settle(tester, 6);
          final saved = editor.applied.single.point;
          final card = metres(saved, under);
          // ignore: avoid_print
          print(
            'PIN ${size.width.round()}x${size.height.round()} zoom $zoom '
            '$name: saved ${card.round()} m, address '
            '${metres(shown, under).round()} m from the pin',
          );
          expect(card, lessThan(3), reason: 'metres from pin to saved point');
          expect(metres(shown, under), lessThan(3), reason: 'address');
          // The map goes back to the search's own view.
          await settle(tester, 10);
        });
      }
    }
  }
}
