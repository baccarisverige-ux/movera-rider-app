// J11 smoother sheet (JOBS-2026-12-23 G: "find the cause first,
// measured"). Choose your ride, 402 x 874, on the release head. The finger
// drags the sheet up from its lowest stop and lets go; every frame (16 ms)
// the sheet's height and the map's camera commands are written down.
//
// Measured on main before job 11: no map command while the finger moved the
// sheet 62 % of its way; then one fitBounds on the map's own 420 ms clock;
// the sheet stood still one whole frame at the release and went on at less
// than half the finger's speed; 420 ms for a slow and a fast drag alike.
// Now the map goes with the sheet, and the sheet with the finger.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../ride_selection/choose_ride_v38_harness.dart';

class _Run {
  final heights = <double>[];
  final fitsWhileDragging = <Duration?>[];
  final fitsAfterRelease = <Duration?>[];
  final fitFrames = <int>[];
  final otherCommands = <String>[];
  int frame = -1;
  double secondFramePx = 0;
  double endHeight = 0;
  int platformWhileDragging = 0;
  double startHeight = 0;

  /// The share of the sheet's whole travel the finger made before the
  /// release (the map had made none of its own by then).
  double get doneByFinger => (endHeight - startHeight).abs() < 1
      ? 0
      : (heights[7] - startHeight) / (endHeight - startHeight);
  List<int> platformAfterRelease = const [];
  double fingerPxPerFrame = 0;
  int settleFrames = 0;
  double firstFramePx = 0;

  @override
  String toString() =>
      'finger ${fingerPxPerFrame.toStringAsFixed(1)} px/frame, first frame '
      'after release ${firstFramePx.toStringAsFixed(1)} px, settle '
      '${settleFrames * 16} ms, map commands while dragging '
      '${fitsWhileDragging.length}, after release $fitsAfterRelease at '
      'frames $fitFrames, second frame ${secondFramePx.toStringAsFixed(1)} '
      'px, end ${endHeight.toStringAsFixed(0)} px, other commands '
      '$otherCommands, map view commands while dragging '
      '$platformWhileDragging, after release at frames $platformAfterRelease, '
      'start ${startHeight.toStringAsFixed(0)} px, done by the finger '
      '${(doneByFinger * 100).round()} %';
}

Future<_Run> _drag(WidgetTester t, {required double step}) async {
  await pumpV38(t);
  // Down to the lowest stop by hand (a fling), as a rider does, so the
  // map is framed for that stop before the measured drag.
  final down = await t.startGesture(
    t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))),
  );
  for (var i = 0; i < 10; i++) {
    await down.moveBy(const Offset(0, 40));
    await t.pump(const Duration(milliseconds: 16));
  }
  await down.up();
  await v38Frames(t, 20);
  final maps = AppScope.instance.maps;
  final run = _Run();
  var dragging = true;
  maps.debugOnFitBounds = (owner, a, b) {
    (dragging ? run.fitsWhileDragging : run.fitsAfterRelease).add(
      maps.debugLastFitDuration,
    );
    if (!dragging) run.fitFrames.add(run.frame);
  };
  maps.debugOnCameraCommand = (owner, target) =>
      run.otherCommands.add('${dragging ? 'drag' : run.frame} $owner');
  addTearDown(() => maps.debugOnFitBounds = null);
  final fake = GoogleMapsFlutterPlatform.instance as FakeMapsPlatform;
  final atStart = fake.cameraUpdates.length;
  final platformFrames = <int>[];
  final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
  run.startHeight = v38SheetPixels(t);
  final gesture = await t.startGesture(t.getCenter(handle));
  // 8 frames of the finger at [step] px a frame, up.
  for (var i = 0; i < 8; i++) {
    await gesture.moveBy(
      Offset(0, -step),
      timeStamp: Duration(milliseconds: 16 * (i + 1)),
    );
    await t.pump(const Duration(milliseconds: 16));
    run.heights.add(v38SheetPixels(t));
  }
  run.fingerPxPerFrame = step;
  run.platformWhileDragging = fake.cameraUpdates.length - atStart;
  var seenCount = fake.cameraUpdates.length;
  dragging = false;
  await gesture.up(timeStamp: const Duration(milliseconds: 16 * 9));
  // The last frame the finger drew.
  var last = run.heights.last;
  var still = 0;
  for (var frame = 0; frame < 200; frame++) {
    run.frame = frame;
    await t.pump(const Duration(milliseconds: 16));
    final now = v38SheetPixels(t);
    if (fake.cameraUpdates.length != seenCount) {
      platformFrames.add(frame);
      seenCount = fake.cameraUpdates.length;
    }
    if (frame == 0) run.firstFramePx = now - last;
    if (frame == 1) run.secondFramePx = now - last;
    // The 560 ms end very softly: read finer than 0.01 (before), or the
    // sheet counts as still while it, and the map with it, still moves.
    if ((now - last).abs() < 0.0001) {
      still++;
    } else if (still < 3) {
      still = 0;
      run.settleFrames = frame + 1;
    }
    run.heights.add(now);
    last = now;
  }
  run.endHeight = last;
  maps.debugOnFitBounds = null;
  maps.debugOnCameraCommand = null;
  run.platformAfterRelease = platformFrames;
  await v38Close(t);
  return run;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = null);

  testWidgets('J11: what the sheet and the map do in a fling', (t) async {
    final slow = await _drag(t, step: 6);
    final fast = await _drag(t, step: 20);
    // ignore: avoid_print
    print('J11 slow: $slow\nJ11 fast: $fast');
    // The slow drag goes back to the lowest stop, the fast one on to MIDDLE.
    expect(slow.endHeight, lessThan(slow.startHeight + 1));
    expect(fast.endHeight, greaterThan(fast.startHeight + 100));
    // 1. The map moves under the finger, in every frame but at most one.
    expect(fast.platformWhileDragging, greaterThanOrEqualTo(7));
    // 2. No flight with a clock of its own; the map's last move is not
    //    later than the sheet's.
    expect(fast.fitsWhileDragging, isEmpty);
    expect(fast.fitsAfterRelease, isEmpty);
    expect(
      fast.platformAfterRelease.last,
      lessThanOrEqualTo(fast.settleFrames),
    );
    // 3. 560 ms, to one frame: the new rider design's own film (owner
    //    2027-01-02); was 340.
    expect(slow.settleFrames * 16, lessThanOrEqualTo(576));
    expect(fast.settleFrames * 16, lessThanOrEqualTo(576));
    // 4. No standstill at the release: on at about the finger's speed.
    expect(fast.firstFramePx, greaterThan(fast.fingerPxPerFrame * 0.4));
    //    (0.6 before: the last 49 points take 560 ms now and never shoot past
    //    the stop, so they begin at 10.5 of the finger's 20 a frame.)
    expect(fast.secondFramePx, greaterThan(fast.fingerPxPerFrame * 0.5));
  });
}
