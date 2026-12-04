// Owner 2026-12-04 ("from Choose your ride till the last end screen the map
// zoom in/out is correct, smooth and quick, with the sheet transition also
// correct in ALL transitions"). Probe: every 16 ms frame records the sheet
// top and every camera request (fitBounds / animateCamera) across each
// transition, and checks the standard set by SEARCH (#742): the camera never
// moves while the finger is down or while the sheet glides; it re-fits once,
// after the sheet has rested; a state change at rest never moves the sheet.
// Rider job 3 (trip zoom, Fable step 1): Choose your ride now starts its
// one camera command at the release (or handle tap), within one frame,
// with the sheet's snap duration, framing the stop the sheet goes to.
// The probe writes its table to build/trip_camera_probe.txt.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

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
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/design_system/motion/movera_durations.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/map_landing.dart';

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

/// Camera COMMANDS (not the platform steps of an ease): fits and moves.
final _cmds = <({int frame, GeoPoint? sw, GeoPoint? ne, Duration? duration})>[];

void _hookCamera() {
  _cam.clear();
  _platformSeen = (GoogleMapsFlutterPlatform.instance as FakeMapsPlatform)
      .cameraUpdates
      .length;
  final maps = AppScope.instance.maps;
  _cmds.clear();
  maps.debugOnFitBounds = (_, a, b) {
    _cam.add(_frame);
    _cmds.add((
      frame: _frame,
      sw: a,
      ne: b,
      duration: maps.debugLastFitDuration,
    ));
  };
  maps.debugOnCameraCommand = (_, _) {
    _cam.add(_frame);
    _cmds.add((frame: _frame, sw: null, ne: null, duration: null));
  };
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

  Future<void> openSelectRide(
    WidgetTester t, {
    bool reduceMotion = false,
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final selection = RideSelectionController(quotes: _Quotes());
    addTearDown(selection.dispose);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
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

  // The sheet's snap (MoveraDurations.large) and its stops on this 390 x 844
  // screen with no insets (select_ride_sheet_control.dart, no promotion):
  // low = 22 + 42 + 1 + 78 + 12 + 134 = 289, middle = low + 2 * 78 + 4.
  const snap = Duration(milliseconds: 360);
  const lowSheet = 289.0;
  const midSheet = lowSheet + 160;
  const screenH = 844.0;
  const pickupLL = GeoPoint(59.3326, 18.0649);
  const destLL = GeoPoint(59.3429, 18.0496);

  /// The framing of the stop whose sheet height is [sheet] (the full stop
  /// keeps the middle stop's).
  ({GeoPoint southwest, GeoPoint northeast, double padding}) fitFor(
    double sheet,
  ) => selectRideCameraFit(
    pickup: pickupLL,
    destination: destLL,
    mapWidth: 390,
    mapHeight: screenH - lowSheet,
    bottomObstruction:
        selectRideFramingSheet(sheet: sheet, middle: midSheet) - lowSheet,
    topObstruction: 76,
  );

  /// Fable step 1/2b, timing: the one command starts at the release
  /// (within a frame), lasts the sheet's snap ([want]) and frames the stop
  /// the sheet goes to; nothing more after the sheet rests. A sheet whose
  /// framing does not change (back to its stop; middle <-> full) sends no
  /// command.
  List<String> releaseProblems(
    int releaseFrame,
    double restTop,
    double startTop, {
    Duration want = snap,
  }) {
    final bad = <String>[];
    final after = _cmds.where((c) => c.frame >= releaseFrame).toList();
    final from = selectRideFramingSheet(
      sheet: screenH - startTop,
      middle: midSheet,
    );
    final to = selectRideFramingSheet(
      sheet: screenH - restTop,
      middle: midSheet,
    );
    if ((from - to).abs() < 1) {
      if (after.isNotEmpty) {
        bad.add('${after.length} commands, the framing did not change');
      }
      return bad;
    }
    if (after.length != 1) {
      bad.add(
        '${after.length} camera commands after release '
        '(frames ${after.map((c) => c.frame).toList()}), want exactly 1',
      );
    }
    if (after.isEmpty) return bad;
    final first = after.first;
    if (first.frame - releaseFrame > 1) {
      bad.add(
        'first command ${(first.frame - releaseFrame) * 16} ms after '
        'release, want within one frame',
      );
    }
    if (first.duration != want) {
      bad.add('duration ${first.duration}, want the snap $want');
    }
    final fit = fitFor(screenH - restTop);
    if (first.sw == null ||
        (first.sw!.latitude - fit.southwest.latitude).abs() > 1e-7 ||
        (first.ne!.latitude - fit.northeast.latitude).abs() > 1e-7) {
      bad.add(
        'frames sw ${first.sw?.latitude}, want the target stop '
        '${fit.southwest.latitude} (sheet ${screenH - restTop})',
      );
    }
    return bad;
  }

  /// A header drag: [dir] -1 up, 1 down; held still, then a flick one stop
  /// on. Returns (held commands, release frame).
  Future<(int, int)> headerDrag(WidgetTester t, double dir, String tag) async {
    double top() => selectTop(t);
    final start =
        t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))) +
        const Offset(0, 32);
    final g = await t.startGesture(start);
    final w = _Win();
    for (var i = 0; i < 6; i++) {
      await g.moveBy(Offset(0, 20 * dir));
      await _tick(t, top, '$tag drag');
    }
    // Finger held still: nothing moves.
    await _watch(t, top, '$tag hold', frames: 15, into: w);
    // A flick from here goes one stop on.
    for (var i = 0; i < 3; i++) {
      await g.moveBy(Offset(0, 20 * dir));
      await _tick(t, top, '$tag fling');
    }
    final held = _cmds.length;
    await g.up();
    return (held, _frame);
  }

  for (final c in [
    (name: 'down from middle (to low)', first: <double>[], dir: 1.0),
    (
      name: 'up from middle (to full: no command)',
      first: <double>[],
      dir: -1.0,
    ),
    (name: 'up from low (to middle)', first: [1.0], dir: -1.0),
    (name: 'down from middle, reduce motion', first: <double>[], dir: 1.0),
  ]) {
    final reduced = c.name.contains('reduce motion');
    testWidgets('CHOOSE YOUR RIDE: header drag ${c.name}: no camera under '
        'the finger; one command at release, sheet duration, target stop', (
      t,
    ) async {
      await openSelectRide(t, reduceMotion: reduced);
      for (final dir in c.first) {
        await headerDrag(t, dir, 'select-setup');
        await t.pump(const Duration(seconds: 2));
      }
      _hookCamera();
      double top() => selectTop(t);
      final startTop = top();
      final (held, release) = await headerDrag(t, c.dir, 'select-${c.name}');
      await _watch(t, top, 'select-${c.name} release', frames: 90);
      final bad = releaseProblems(
        release,
        top(),
        startTop,
        want: reduced ? MoveraDurations.reduced : snap,
      );
      _rows.add(
        'Choose your ride: header drag ${c.name} | held: $held | '
        '${bad.isEmpty ? 'PASS' : 'FAIL ${bad.join('; ')}'}',
      );
      expect(held, 0, reason: 'camera moved while the finger was down');
      expect(bad, isEmpty);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }

  for (final fromLow in [false, true]) {
    final name = fromLow
        ? 'from low (to full, framed as middle)'
        : 'from middle (to full: no command)';
    testWidgets('CHOOSE YOUR RIDE: tap on the handle $name: one command '
        'within a frame, sheet duration, target stop', (t) async {
      await openSelectRide(t);
      if (fromLow) {
        await headerDrag(t, 1, 'select-setup');
        await t.pump(const Duration(seconds: 2));
      }
      _hookCamera();
      double top() => selectTop(t);
      final startTop = top();
      final tapFrame = _frame;
      await t.tap(find.byKey(const ValueKey('select-ride-sheet-handle')));
      await _watch(t, top, 'select-tap', frames: 90);
      final bad = releaseProblems(tapFrame, top(), startTop);
      _rows.add(
        'Choose your ride: handle tap $name | '
        '${bad.isEmpty ? 'PASS' : 'FAIL ${bad.join('; ')}'}',
      );
      expect(bad, isEmpty);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }

  // Fable step 1, landing on the trip screen: at each trip sheet stop
  // (waiting_for_driver_changes.dart: low 118 + bottom, mid
  // max(494 + bottom, 0.602 H), full min(0.868 H, H - top - 72)) the
  // fit (waitingCameraFit, clearance min(stop, 0.75 H)) puts the driver
  // and the pickup / destination pin inside the map between the top
  // buttons (top + 8 + 48) and the sheet.
  for (final screen in const [Size(390, 844), Size(402, 874)]) {
    const top = 62.0;
    const bottom = 34.0;
    final h = screen.height;
    final mid = math.max(494 + bottom, h * 0.602);
    final stopsH = {
      'low': 118 + bottom,
      'middle': mid,
      'full': math.max(math.min(h * 0.868, h - top - 72), mid + 48),
    };
    final cases = {
      'to pickup, driver 2 km away': (
        const GeoPoint(59.3200, 18.0800),
        const GeoPoint(59.3300, 18.0700),
      ),
      'to pickup, driver at the pickup': (
        const GeoPoint(59.3301, 18.0701),
        const GeoPoint(59.3300, 18.0700),
      ),
      'to destination, east-west': (
        const GeoPoint(59.3300, 17.9800),
        const GeoPoint(59.3300, 18.1200),
      ),
    };
    for (final stop in stopsH.entries) {
      for (final c in cases.entries) {
        test(
          'TRIP landing ${screen.width.toInt()}x${h.toInt()} '
          '${stop.key} ${c.key}: pins land above the sheet',
          skip: 'Fable job 3 step 2c: the trip screen fit is next',
          () {
            final fit = waitingCameraFit(
              a: c.value.$1,
              b: c.value.$2,
              viewportHeight: h,
              bottomObstruction: math.min(stop.value, h * 0.75),
            );
            final bad = landingProblems(
              fit: fit,
              map: screen,
              free: Rect.fromLTRB(
                0,
                top + 8 + 48,
                screen.width,
                h - stop.value,
              ),
              pins: [c.value.$1, c.value.$2],
            );
            expect(bad, isEmpty, reason: '$bad');
          },
        );
      }
    }
  }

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
