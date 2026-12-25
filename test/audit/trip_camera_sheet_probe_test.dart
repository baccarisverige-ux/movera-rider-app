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
// Plan job 11 (owner 2026-12-22, "when you move the sheet, the map move with
// the sheet"): on phones Choose your ride's map goes with the sheet, with no
// command of its own (ride_selection/job11_map_in_step_test.dart). Its tests
// here keep the one-command way for the web, which still has it, and as the
// phones' way back.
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
import 'package:movera_rider/shared/design_system/motion/movera_curves.dart';
import 'package:movera_rider/shared/design_system/motion/movera_durations.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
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
final _cmds =
    <
      ({
        int frame,
        GeoPoint? sw,
        GeoPoint? ne,
        Duration? duration,
        Curve? curve,
      })
    >[];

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
      curve: maps.debugLastFitCurve,
    ));
  };
  maps.debugOnCameraCommand = (_, _) {
    _cam.add(_frame);
    _cmds.add((frame: _frame, sw: null, ne: null, duration: null, curve: null));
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
    selectRideMapFollowsSheet = false;
  });
  tearDown(() {
    selectRideMapFollowsSheet = true;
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

  // RIDER-CHOOSE-RIDE-V38: the sheet's snap (selectRideSnapDuration, 420 ms
  // since CHOOSE-RIDE-REDESIGN R-5, its own curve) and its stops on this
  // 390 x 844 screen with no insets (select_ride_sheet_control.dart): low =
  // 22 (handle row) + 2 + 104 (the LOW card) + 12 + 131 (footer) = 271,
  // middle = low + 2 * 87 - 4.
  // CHOOSE-RIDE-REDESIGN fix 5: rows x 1.12 (78 -> 87; the LOW card 95 ->
  // 104) move both stops; deliberate update, was 262 / low + 152.
  // Exact-v2 mockup (owner after TestFlight 92): low = 61 (22 handle row +
  // 39 "Choose a ride" title block) + 18 (list top) + 86 (the LOW card, no
  // description) + 15 + 142 (footer) = 322, middle = low + 205 (two rows
  // with their descriptions). Was 271 / low + 170.
  // Owner after TestFlight 92: the LOW card sits on the pay row (- 8, was
  // + 15) and carries the chosen ride's RECOMMENDED line (86 + 26 = 112):
  // low = 61 + 18 + 112 - 8 + 142 = 325 (was 322); middle = low + 205.
  // Owner 2026-12-10: the badge line shows at FULL only, so the LOW card is
  // 86 again: low = 61 + 18 + 86 - 8 + 142 = 299 (was 325).
  const snap = selectRideSnapDuration;
  // Owner final-set-v2.png: the LOW card's 3.3 pt foot (89.3, was 86) and
  // MIDDLE = low + 2 x 101 + 25 = low + 227 (was + 205): 302.3 / 529.3.
  // Owner 2026-12-10 (sheet top D, Uber-like): the fixed header is 42 (16
  // handle row + 26 title block) and the list 10 under it (was 61 and 18).
  // Owner 2026-12-10 (handle-only top): 13 pt handle row, no title block.
  // Owner 2026-12-23 (decision 197): the frame stands on the payment line,
  // 8 pt lower than before; the middle stop did not move.
  const lowSheet = 13.0 + 10 + 89.3 - 8 - 8 + 142;
  const midSheet = lowSheet + 8 + 227;
  const screenH = 844.0;
  const pickupLL = GeoPoint(59.3326, 18.0649);
  const destLL = GeoPoint(59.3429, 18.0496);

  testWidgets('the probe\'s stop heights are the sheet\'s own', (t) async {
    await openSelectRide(t);
    final sheet = t.widget<DraggableScrollableSheet>(
      find.byKey(const ValueKey('select-ride-sheet')),
    );
    expect(sheet.minChildSize * screenH, closeTo(lowSheet, 0.5));
    expect(sheet.snapSizes!.first * screenH, closeTo(midSheet, 0.5));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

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
    int within = 1,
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
    if (first.frame - releaseFrame > within) {
      bad.add(
        'first command ${(first.frame - releaseFrame) * 16} ms after '
        'release, want within $within frame(s)',
      );
    }
    if (first.duration != want) {
      bad.add('duration ${first.duration}, want the snap $want');
    }
    if (first.curve != selectRideSnapCurve) {
      bad.add('curve ${first.curve}, want selectRideSnapCurve');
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
    // RIDER-CHOOSE-RIDE-V38: no title any more; the header is the 44 pt
    // handle row.
    final start = t.getCenter(
      find.byKey(const ValueKey('select-ride-sheet-handle')),
    );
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

  // ---- Fable job 3 step 2c: a drag on the ride LIST (not the header). ----
  Offset listPoint(WidgetTester t) => Offset(195, selectTop(t) + 100);

  /// Drags the ride list by [dy] px in [steps] frames, holds [hold] frames,
  /// lifts. Returns (commands while the finger was down, lift frame).
  Future<(int, int)> listDrag(
    WidgetTester t,
    double dy, {
    int steps = 5,
    int hold = 0,
    List<double>? path,
    String tag = 'list',
  }) async {
    double top() => selectTop(t);
    final before = _cmds.length;
    // Real event times, so the release has the finger's velocity.
    var ms = 0;
    final g = await t.startGesture(listPoint(t));
    for (final step in path ?? List<double>.filled(steps, dy / steps)) {
      ms += 16;
      await g.moveBy(Offset(0, step), timeStamp: Duration(milliseconds: ms));
      await _tick(t, top, '$tag drag');
    }
    for (var i = 0; i < hold; i++) {
      ms += 16;
      await g.moveBy(Offset.zero, timeStamp: Duration(milliseconds: ms));
      await _tick(t, top, '$tag hold');
    }
    final held = _cmds.length - before;
    await g.up(timeStamp: Duration(milliseconds: ms + 1));
    return (held, _frame);
  }

  Future<void> toLow(WidgetTester t) async {
    await headerDrag(t, 1, 'select-setup');
    await t.pump(const Duration(seconds: 2));
  }

  // At the low stop only the chosen ride shows (its own row in the list,
  // drawn on the pay card; owner, final: no LOW card over the list); the
  // list itself is dragged from the middle stop.
  for (final c in [
    (name: 'down from middle (to low)', low: false, dy: 150.0),
    (name: 'up from middle (to full: no command)', low: false, dy: -150.0),
  ]) {
    testWidgets('CHOOSE YOUR RIDE 2c: list drag ${c.name} and lift: one '
        'command by the 2nd frame, 360 ms snap curve, the stop it lands on', (
      t,
    ) async {
      await openSelectRide(t);
      if (c.low) await toLow(t);
      _hookCamera();
      double top() => selectTop(t);
      final startTop = top();
      final (held, lift) = await listDrag(t, c.dy, tag: 'list ${c.name}');
      await _watch(t, top, 'list ${c.name} release', frames: 90);
      final bad = releaseProblems(lift, top(), startTop, within: 2);
      if ((top() - startTop).abs() < 1) bad.add('the sheet did not move');
      if (c.name.contains('no command') && _cmds.isNotEmpty) {
        bad.add('${_cmds.length} commands for middle -> full');
      }
      _rows.add(
        'Choose your ride 2c: list drag ${c.name} | held: $held | '
        '${bad.isEmpty ? 'PASS' : 'FAIL ${bad.join('; ')}'}',
      );
      expect(held, 0, reason: 'camera moved while the finger was down');
      expect(bad, isEmpty);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }

  testWidgets('CHOOSE YOUR RIDE 2c: list lifted with the sheet exactly on '
      'its stop: no camera command', (t) async {
    await openSelectRide(t);
    _hookCamera();
    double top() => selectTop(t);
    final startTop = top();
    final (held, _) = await listDrag(
      t,
      0,
      path: const [-10, -10, -10, 10, 10, 10],
      hold: 10,
      tag: 'list on-stop',
    );
    await _watch(t, top, 'list on-stop release', frames: 60);
    expect((top() - startTop).abs(), lessThan(1));
    expect(held, 0);
    expect(_cmds, isEmpty, reason: 'frames ${_cmds.map((c) => c.frame)}');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('CHOOSE YOUR RIDE 2c: scrolling the list inside the full '
      'sheet: no camera command', (t) async {
    await openSelectRide(t);
    await t.tap(find.byKey(const ValueKey('select-ride-sheet-handle')));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    _hookCamera();
    double top() => selectTop(t);
    final startTop = top();
    expect(
      startTop,
      lessThan(120),
      reason: 'the sheet is full (v38: top 108 on 390x844)',
    );
    final (held, _) = await listDrag(t, -120, tag: 'list full-scroll');
    await _watch(t, top, 'list full-scroll release', frames: 60);
    expect((top() - startTop).abs(), lessThan(1), reason: 'sheet moved');
    expect(held, 0);
    expect(_cmds, isEmpty, reason: 'frames ${_cmds.map((c) => c.frame)}');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('CHOOSE YOUR RIDE 2c: a wrong guess is corrected once, '
      '360 ms snap curve, not the 700 ms flight', (t) async {
    await openSelectRide(t);
    _hookCamera();
    double top() => selectTop(t);
    // A flick down from the middle: the camera starts for the low stop...
    final (_, lift) = await listDrag(t, 150, tag: 'list wrong-guess');
    for (var i = 0; i < 3; i++) {
      await _tick(t, top, 'list wrong-guess glide');
    }
    // ...but the sheet is sent back to the middle stop.
    final sheet = t.widget<DraggableScrollableSheet>(
      find.byKey(const ValueKey('select-ride-sheet')),
    );
    unawaited(
      sheet.controller!.animateTo(
        midSheet / screenH,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      ),
    );
    await _watch(t, top, 'list wrong-guess release', frames: 90);
    expect(screenH - top(), closeTo(midSheet, 1.5));
    final after = _cmds.where((c) => c.frame >= lift).toList();
    final bad = <String>[];
    if (after.length != 2) {
      bad.add('${after.length} commands (want the guess + 1 correction)');
    }
    if (after.isNotEmpty) {
      final last = after.last;
      final want = fitFor(midSheet);
      if (last.duration != snap) bad.add('correction ${last.duration}');
      if (last.curve != selectRideSnapCurve) bad.add('curve ${last.curve}');
      if (last.sw == null ||
          (last.sw!.latitude - want.southwest.latitude).abs() > 1e-7) {
        bad.add('correction does not frame the middle stop');
      }
    }
    _rows.add(
      'Choose your ride 2c: wrong guess corrected | '
      '${bad.isEmpty ? 'PASS' : 'FAIL ${bad.join('; ')}'}',
    );
    expect(bad, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('CHOOSE YOUR RIDE 2c: a finger down again while the camera '
      'moves stops it within one frame', (t) async {
    await openSelectRide(t);
    _hookCamera();
    double top() => selectTop(t);
    final fake = GoogleMapsFlutterPlatform.instance as FakeMapsPlatform;
    await listDrag(t, 150, tag: 'list stop');
    for (var i = 0; i < 4; i++) {
      await _tick(t, top, 'list stop glide');
    }
    final g = await t.startGesture(listPoint(t));
    await _tick(t, top, 'list stop down');
    final atDown = fake.cameraUpdates.length;
    for (var i = 0; i < 20; i++) {
      await _tick(t, top, 'list stop held');
    }
    final moved = fake.cameraUpdates.length - atDown;
    _rows.add(
      'Choose your ride 2c: finger down stops the camera | camera steps '
      'after: $moved | ${moved == 0 ? 'PASS' : 'FAIL'}',
    );
    expect(moved, 0, reason: 'the camera kept moving under the finger');
    await g.up();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  // Fable step 1, landing on the trip screen: at each trip sheet stop
  // (waiting_for_driver_changes.dart: low 118 + bottom, mid
  // max(494 + bottom, 0.602 H), full min(0.868 H, H - top - 72)) the
  // fit (waitingSheetFit: the full stop framed as the middle) puts the driver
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
          '${stop.key} ${c.key}: '
          '${stop.key == 'full' ? 'same camera as the middle stop' : 'pins land above the sheet'}',
          () {
            ({GeoPoint southwest, GeoPoint northeast, double padding}) at(
              double sheet,
            ) => waitingSheetFit(
              driver: c.value.$1,
              target: c.value.$2,
              viewport: screen,
              topInset: top,
              sheet: sheet,
              middle: mid,
            );
            final fit = at(stop.value);
            if (stop.key == 'full') {
              final m = at(mid);
              expect(
                '${fit.southwest.latitude},${fit.southwest.longitude},'
                    '${fit.northeast.latitude},${fit.northeast.longitude}',
                '${m.southwest.latitude},${m.southwest.longitude},'
                    '${m.northeast.latitude},${m.northeast.longitude}',
              );
              return;
            }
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
    // The versions of the ride before would make this one's news old.
    AppScope.instance.ride
      ..rideId = null
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.driverAssigned, id: 'probe');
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
    if (s != RideStatus.driverAssigned) {
      feed.status(s, d);
      // The map paints by the wall clock (400 ms): the fix is a later one.
      await t.pump();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)),
      );
    }
    feed.fix(s, d, 59.32, 18.08);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return feed;
  }

  const sk = ValueKey<String>('waiting-sheet-card');
  // The trip panel's middle stop on this 390 x 844 screen, no insets.
  const tripMid = 508.088;
  double tripTop(WidgetTester t) => t.getRect(find.byKey(sk)).top;

  for (final s in [
    RideStatus.driverAssigned,
    RideStatus.driverArriving,
    RideStatus.tripInProgress,
    RideStatus.approachingDropoff,
  ]) {
    testWidgets('TRIP ${s.name}: driver fixes while the finger holds the '
        'sheet never move the camera; it leaves at the release', (t) async {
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
      // Rider job 3 (Fable 2d): the camera leaves with the sheet at the
      // release (one command in that frame), then at most one re-fit after
      // the settle for the driver fixes held back meanwhile.
      final after = _cmds.where((c) => c.frame >= w.fingerUp).toList();
      final ok =
          after.isNotEmpty &&
          after.first.frame - w.fingerUp <= 1 &&
          after.length <= 2;
      final v =
          'commands ${after.length} (frames ${after.map((c) => c.frame)}) '
          '| ${ok ? 'PASS' : 'FAIL'}';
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
        'rests on its stop, the camera re-fits at most once', (t) async {
      final feed = await openTrip(t, pair[0]);
      _hookCamera();
      double top() => tripTop(t);
      final before = top();
      double here() =>
          (t.state(find.byType(WaitingForDriver)) as dynamic).debugHereOpen
              as double;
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
      // Owner 2026-12-25 (SPEC-DRIVER-HERE.md point 1): as the driver is
      // here the sheet opens by itself, and as the trip starts it goes on to
      // the trip panel's stop. Everywhere else it stays.
      final goes = switch (pair[1]) {
        RideStatus.driverWaiting => here(),
        RideStatus.tripStarted => tripMid,
        _ => screenH - before,
      };
      final left = (screenH - top() - goes).abs();
      final ok = left < 1 && w.camFrames.length <= 2;
      _rows.add(
        '${pair[0].name} -> ${pair[1].name} (at rest) | sheet moved '
        '${moved.toStringAsFixed(1)} pt | camera ${w.camFrames.length} '
        '(frames ${w.camFrames}) | ${ok ? 'PASS' : 'FAIL'}',
      );
      expect(left, lessThan(1), reason: 'at ${screenH - top()}, not $goes');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    });
  }

  // ---- Fable job 3 step 2d: the trip camera moves with the sheet. ----
  // Stops on this 390 x 844 screen, no insets: low 118, middle
  // max(494, 0.602 * 844).
  const driverLL = GeoPoint(59.32, 18.08);
  // Owner 2026-12-25: these stops are the trip panel's, so it frames the
  // destination; before the pickup the map keeps the closed sheet's room
  // (test/driver_here).
  const destLL2 = GeoPoint(59.34, 18.06);

  ({GeoPoint southwest, GeoPoint northeast, double padding}) tripFit(
    double sheet,
  ) => waitingSheetFit(
    driver: driverLL,
    target: destLL2,
    viewport: const Size(390, screenH),
    // Plan job 18: over a high sheet the map box stands up by this, so the
    // same framing on the screen is this much lower in the box.
    topInset: LogoOverSheet.lift(math.min(sheet, tripMid), screenH),
    sheet:
        math.min(sheet, tripMid) -
        LogoOverSheet.lift(math.min(sheet, tripMid), screenH),
    middle: tripMid,
  );

  /// A quick drag of the trip sheet by [dy] (flick), then lift.
  Future<int> tripFlick(WidgetTester t, double dy, String tag) async {
    double top() => tripTop(t);
    final g = await t.startGesture(Offset(195, top() + 11));
    var ms = 0;
    for (var i = 0; i < 4; i++) {
      ms += 16;
      await g.moveBy(Offset(0, dy / 4), timeStamp: Duration(milliseconds: ms));
      await _tick(t, top, '$tag drag');
    }
    await g.up(timeStamp: Duration(milliseconds: ms + 1));
    return _frame;
  }

  List<String> tripReleaseProblems(int release, double restSheet) {
    final bad = <String>[];
    final fits = _cmds.where((c) => c.frame >= release).toList();
    if (fits.length != 1) {
      bad.add(
        '${fits.length} commands (frames ${fits.map((c) => c.frame)}), '
        'want exactly 1',
      );
    }
    if (fits.isEmpty) return bad;
    final f = fits.first;
    if (f.frame - release > 1) {
      bad.add('first command ${(f.frame - release) * 16} ms after release');
    }
    // The trip sheet keeps its 360 ms snap (only Choose your ride changed).
    if (f.duration != const Duration(milliseconds: 360)) {
      bad.add('duration ${f.duration}');
    }
    if (f.curve != MoveraCurves.snap) bad.add('curve ${f.curve}');
    final want = tripFit(restSheet);
    if (f.sw == null ||
        (f.sw!.latitude - want.southwest.latitude).abs() > 1e-6 ||
        (f.ne!.latitude - want.northeast.latitude).abs() > 1e-6 ||
        (f.sw!.longitude - want.southwest.longitude).abs() > 1e-6) {
      bad.add('frames ${f.sw?.latitude}, want stop $restSheet');
    }
    return bad;
  }

  testWidgets('TRIP 2d: drag middle -> low and release: one command in the '
      'release frame, 360 ms snap curve, framing low; none after the '
      'settle', (t) async {
    await openTrip(t, RideStatus.tripInProgress);
    _hookCamera();
    double top() => tripTop(t);
    final release = await tripFlick(t, 160, 'trip-2d down');
    await _watch(t, top, 'trip-2d down release', frames: 90);
    final rest = screenH - top();
    expect(rest, closeTo(118, 2), reason: 'landed at $rest');
    final bad = tripReleaseProblems(release, rest);
    _rows.add('TRIP 2d: middle -> low | ${bad.isEmpty ? 'PASS' : 'FAIL $bad'}');
    expect(bad, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('TRIP 2d: flick up from low lands on middle and the camera '
      'frames middle (velocity sign)', (t) async {
    await openTrip(t, RideStatus.tripInProgress);
    double top() => tripTop(t);
    await tripFlick(t, 160, 'trip-2d setup');
    await t.pump(const Duration(seconds: 2));
    _hookCamera();
    final release = await tripFlick(t, -80, 'trip-2d up');
    await _watch(t, top, 'trip-2d up release', frames: 90);
    final rest = screenH - top();
    expect(rest, closeTo(tripMid, 2), reason: 'landed at $rest');
    final bad = tripReleaseProblems(release, rest);
    _rows.add('TRIP 2d: low -> middle | ${bad.isEmpty ? 'PASS' : 'FAIL $bad'}');
    expect(bad, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('TRIP 2d: middle -> full sends no camera command', (t) async {
    await openTrip(t, RideStatus.tripInProgress);
    _hookCamera();
    double top() => tripTop(t);
    await tripFlick(t, -160, 'trip-2d full');
    await _watch(t, top, 'trip-2d full release', frames: 90);
    expect(screenH - top(), greaterThan(tripMid + 20));
    expect(_cmds, isEmpty, reason: 'frames ${_cmds.map((c) => c.frame)}');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('TRIP 2d: driver fixes during the glide do not move the '
      'camera; the first fix after rest does', (t) async {
    final feed = await openTrip(t, RideStatus.tripInProgress);
    _hookCamera();
    double top() => tripTop(t);
    final release = await tripFlick(t, 160, 'trip-2d fix');
    await _tick(t, top, 'trip-2d fix glide');
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 450)),
    );
    feed.fix(RideStatus.tripInProgress, d, 59.321, 18.08);
    // Still inside the 360 ms glide.
    await _watch(t, top, 'trip-2d fix glide', frames: 18);
    final duringGlide = _cmds.where((c) => c.frame >= release).length;
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 450)),
    );
    feed.fix(RideStatus.tripInProgress, d, 59.322, 18.08);
    await _watch(t, top, 'trip-2d fix rest', frames: 60);
    final total = _cmds.where((c) => c.frame >= release).length;
    _rows.add(
      'TRIP 2d: fixes during glide -> $duringGlide commands, after rest '
      '-> ${total - duringGlide} | '
      '${duringGlide == 1 && total > 1 ? 'PASS' : 'FAIL'}',
    );
    expect(duringGlide, 1, reason: 'only the release fit during the glide');
    expect(total, greaterThan(1), reason: 'the fix after rest re-fits');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });
}
