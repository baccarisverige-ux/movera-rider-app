// Owner 2026-12-04 ("from Choose your ride till the last end screen the map
// zoom in/out is correct, smooth and quick, with the sheet transition also
// correct in ALL transitions"). Probe: every 16 ms frame records the sheet
// top and every camera request (fitBounds / animateCamera) across each
// transition, and checks the standard set by SEARCH (#742): the camera never
// moves while the finger is down or while the sheet glides; it re-fits once,
// after the sheet has rested; a state change at rest never moves the sheet.
// The probe writes its table to build/trip_camera_probe.txt.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

class _Quotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) => Future<RideQuote>.value(
    RideQuote(
      id: 'q-$rideType',
      rideType: rideType,
      totalMinor: 25900,
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'sig',
    ),
  );
}

class _NoCars implements NearbyCarsSource {
  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) async =>
      const NearbyCarsAnswer(cars: [], refresh: Duration(seconds: 30));
}

class _Feed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  var _seq = 0;
  void status(RideStatus s, MatchedDriver d) => events.add(
    RideRealtimeEvent(
      rideId: 'probe',
      status: s,
      sequence: ++_seq,
      version: _seq,
      driver: d,
    ),
  );
  void fix(RideStatus s, MatchedDriver d, double lat, double lng) => events.add(
    RideRealtimeEvent(
      rideId: 'probe',
      status: s,
      sequence: ++_seq,
      version: _seq,
      driver: d,
      latitude: lat,
      longitude: lng,
      locationAt: DateTime.now(),
      etaSeconds: 300,
      kind: RealtimeKind.location,
    ),
  );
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

/// Camera requests, stamped with the probe frame they happened in.
final _cam = <int>[];
var _frame = 0;
var _platformSeen = 0;
final _out = StringBuffer();
final _rows = <String>[];

void _hookCamera() {
  _cam.clear();
  _platformSeen = (GoogleMapsFlutterPlatform.instance as FakeMapsPlatform)
      .cameraUpdates
      .length;
  final maps = AppScope.instance.maps;
  maps.debugOnFitBounds = (_, _, _) => _cam.add(_frame);
  maps.debugOnCameraCommand = (_, _) => _cam.add(_frame);
}

/// One 16 ms frame; logs the sheet top.
Future<double> _tick(WidgetTester t, double Function() top, String tag) async {
  await t.pump(const Duration(milliseconds: 16));
  _frame++;
  final fake = GoogleMapsFlutterPlatform.instance as FakeMapsPlatform;
  final n = fake.cameraUpdates.length;
  if (n != _platformSeen) {
    _platformSeen = n;
    _cam.add(_frame);
  }
  final y = top();
  final c = _cam.where((f) => f == _frame).length;
  _out.writeln(
    '$tag f$_frame t=${_frame * 16}ms top=${y.toStringAsFixed(1)}'
    '${c > 0 ? ' CAMERA x$c' : ''}',
  );
  return y;
}

/// Result of one transition window.
class _Win {
  int lastSheetMove = -1; // frame
  final camFrames = <int>[];
  int fingerUp = -1;
}

/// Frames until the sheet has been still for 40 frames; records moves.
Future<_Win> _watch(
  WidgetTester t,
  double Function() top,
  String tag, {
  int frames = 90,
  _Win? into,
}) async {
  final w = into ?? _Win();
  var last = top();
  final from = _frame;
  for (var i = 0; i < frames; i++) {
    final y = await _tick(t, top, tag);
    if ((y - last).abs() > 0.05) w.lastSheetMove = _frame;
    last = y;
  }
  w.camFrames.addAll(_cam.where((f) => f > from));
  return w;
}

String _verdict(_Win w, {required bool cameraExpected}) {
  final during = w.camFrames
      .where((f) => w.lastSheetMove >= 0 && f <= w.lastSheetMove)
      .length;
  final after = w.camFrames
      .where((f) => w.lastSheetMove < 0 || f > w.lastSheetMove)
      .toList();
  final ok = during == 0 && (!cameraExpected || after.isNotEmpty);
  final delay = after.isEmpty || w.lastSheetMove < 0
      ? '-'
      : '${(after.first - w.lastSheetMove) * 16} ms after settle';
  return 'camera ${w.camFrames.length} (during sheet move/finger: $during, '
      'after settle: ${after.length}, first $delay) | '
      '${ok ? 'PASS' : 'FAIL'}';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    _frame = 0;
  });
  tearDown(() {
    AppScope.instance.maps.debugOnFitBounds = null;
    AppScope.instance.maps.debugOnCameraCommand = null;
  });
  tearDownAll(() {
    Directory('build').createSync(recursive: true);
    File(
      'build/trip_camera_probe.txt',
    ).writeAsStringSync('${_rows.join('\n')}\n\n--- per frame ---\n$_out');
  });

  Future<void> openSelectRide(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final selection = RideSelectionController(quotes: _Quotes());
    addTearDown(selection.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Sergels torg',
          destinationAddress: 'Odenplan',
          pickupPosition: const LatLng(59.3326, 18.0649),
          destinationPosition: const LatLng(59.3429, 18.0496),
          pickupAlreadyConfirmed: true,
          selection: selection,
          nearbyCars: _NoCars(),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  double selectTop(WidgetTester t) =>
      t.getTopLeft(find.byKey(const ValueKey('select-ride-sheet-handle'))).dy;

  for (final dir in [-1.0, 1.0]) {
    final name = dir < 0 ? 'up' : 'down';
    testWidgets('CHOOSE YOUR RIDE: header drag $name + release: camera only '
        'after the sheet settles', (t) async {
      await openSelectRide(t);
      _hookCamera();
      double top() => selectTop(t);
      final start =
          t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))) +
          const Offset(0, 32);
      final g = await t.startGesture(start);
      final w = _Win();
      for (var i = 0; i < 6; i++) {
        await g.moveBy(Offset(0, 20 * dir));
        await _tick(t, top, 'select-$name drag');
      }
      // Finger held still: nothing moves.
      await _watch(t, top, 'select-$name hold', frames: 15, into: w);
      final heldCam = _cam.length;
      await g.up();
      w.fingerUp = _frame;
      await _watch(t, top, 'select-$name release', frames: 90, into: w);
      final v = _verdict(w, cameraExpected: dir > 0);
      _rows.add(
        'Choose your ride: header drag $name, release | sheet glides '
        'to the next stop | held: $heldCam | $v',
      );
      expect(heldCam, 0, reason: 'camera moved while the finger was down');
      expect(v, endsWith('PASS'), reason: v);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('CHOOSE YOUR RIDE: tap on the handle (programmatic snap): '
      'camera only after the sheet settles', (t) async {
    await openSelectRide(t);
    _hookCamera();
    double top() => selectTop(t);
    await t.tap(find.byKey(const ValueKey('select-ride-sheet-handle')));
    final w = await _watch(t, top, 'select-tap', frames: 90);
    final v = _verdict(w, cameraExpected: false);
    _rows.add('Choose your ride: handle tap (programmatic) | animates | $v');
    expect(v, endsWith('PASS'), reason: v);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  const d = MatchedDriver(id: 'a', firstName: 'Anna', plate: 'ABC123');
  const pickup = LatLng(59.33, 18.07);
  const dest = LatLng(59.34, 18.06);

  Future<_Feed> openTrip(WidgetTester t, RideStatus s) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
      id: 'probe',
    );
    final feed = _Feed();
    await t.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'P',
          destinationAddress: 'D',
          pickupPosition: pickup,
          destinationPosition: dest,
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          driver: d,
          realtime: feed,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    if (s != RideStatus.driverAssigned) feed.status(s, d);
    feed.fix(s, d, 59.32, 18.08);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return feed;
  }

  const sk = ValueKey<String>('waiting-sheet-card');
  double tripTop(WidgetTester t) => t.getRect(find.byKey(sk)).top;

  for (final s in [
    RideStatus.driverAssigned,
    RideStatus.driverArriving,
    RideStatus.tripInProgress,
    RideStatus.approachingDropoff,
  ]) {
    testWidgets('TRIP ${s.name}: driver fixes while the finger holds the '
        'sheet never move the camera; one re-fit after the settle', (t) async {
      final feed = await openTrip(t, s);
      _hookCamera();
      double top() => tripTop(t);
      final g = await t.startGesture(Offset(195, top() + 11));
      await _tick(t, top, 'trip-${s.name} down');
      final w = _Win();
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(0, 25));
        await _tick(t, top, 'trip-${s.name} drag');
      }
      // Finger held 1.6 s while the driver moves (fixes every 400 ms).
      for (var k = 0; k < 4; k++) {
        // The map throttles paints by the wall clock (400 ms): let real
        // time pass as it does between fixes on a phone (2-3 s apart).
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 450)),
        );
        feed.fix(s, d, 59.32 + 0.002 * (k + 1), 18.08);
        await _watch(t, top, 'trip-${s.name} hold+fix', frames: 25, into: w);
      }
      final held = _cam.length;
      await g.up();
      w.fingerUp = _frame;
      await _watch(t, top, 'trip-${s.name} release', frames: 90, into: w);
      final v = _verdict(w, cameraExpected: true);
      _rows.add(
        'TRIP ${s.name}: drag held 1.6 s with 4 driver fixes, '
        'release | sheet 1:1 then snaps | held: $held | $v',
      );
      expect(held, 0, reason: 'camera moved while the finger was down');
      expect(v, endsWith('PASS'), reason: v);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    });
  }

  for (final pair in [
    [RideStatus.driverAssigned, RideStatus.driverArriving],
    [RideStatus.driverArriving, RideStatus.driverWaiting],
    [RideStatus.driverWaiting, RideStatus.tripStarted],
    [RideStatus.tripStarted, RideStatus.tripInProgress],
    [RideStatus.tripInProgress, RideStatus.approachingDropoff],
  ]) {
    testWidgets('TRIP ${pair[0].name} -> ${pair[1].name} at rest: the sheet '
        'stays, the camera re-fits at most once', (t) async {
      final feed = await openTrip(t, pair[0]);
      _hookCamera();
      double top() => tripTop(t);
      final before = top();
      feed.status(pair[1], d);
      feed.fix(pair[1], d, 59.335, 18.065);
      final w = await _watch(
        t,
        top,
        '${pair[0].name}->${pair[1].name}',
        frames: 120,
      );
      final moved = (top() - before).abs();
      // A new target (pickup -> destination) is one eased re-fit.
      final ok = moved < 1 && w.camFrames.length <= 2;
      _rows.add(
        '${pair[0].name} -> ${pair[1].name} (at rest) | sheet moved '
        '${moved.toStringAsFixed(1)} pt | camera ${w.camFrames.length} '
        '(frames ${w.camFrames}) | ${ok ? 'PASS' : 'FAIL'}',
      );
      expect(moved, lessThan(1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    });
  }
}
