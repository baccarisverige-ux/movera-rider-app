// J11 smoother sheet (JOBS-2026-12-23 G: "find the cause first,
// measured"). Choose your ride, 402 x 874, on the release head. The finger
// drags the sheet up from its lowest stop and lets go; every frame (16 ms)
// the sheet's height and the map's camera commands are written down.
//
// What this measures (the test holds today's numbers, so it turns red when
// job 11 is built and must then be changed with it):
// 1. While the finger drags, the map gets no command: it stands still and
//    the sheet slides over it.
// 2. At the release the map gets one fitBounds with its own 420 ms and
//    curve: from then on the map runs on its own clock, not on the sheet's
//    position (on the phone, Google's animation; nothing ties the two).
// 3. The snap after the release is 420 ms whatever the finger's speed and
//    the distance left: a slow and a fast fling end at the same moment.
// 4. The snap does not start at the finger's speed: the first frame after
//    the release moves at a speed set by the curve and the distance left.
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
    await gesture.moveBy(Offset(0, -step));
    await t.pump(const Duration(milliseconds: 16));
    run.heights.add(v38SheetPixels(t));
  }
  run.fingerPxPerFrame = step;
  run.platformWhileDragging = fake.cameraUpdates.length - atStart;
  var seenCount = fake.cameraUpdates.length;
  dragging = false;
  await gesture.up();
  var last = v38SheetPixels(t);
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
    if ((now - last).abs() < 0.01) {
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

  testWidgets('J11 today: what the sheet and the map do in a fling', (t) async {
    final slow = await _drag(t, step: 6);
    final fast = await _drag(t, step: 20);
    // ignore: avoid_print
    print('J11 slow: $slow\nJ11 fast: $fast');
    // The slow drag goes back to the lowest stop (no new framing, no map
    // command); the fast one goes on to the middle stop.
    expect(slow.endHeight, lessThan(slow.startHeight + 1));
    expect(fast.endHeight, greaterThan(fast.startHeight + 100));
    // 1. The map stands still under the finger: no command while the
    //    finger moved the sheet 141 of its 227 px to the stop (62 %).
    expect(fast.fitsWhileDragging, isEmpty);
    expect(fast.platformWhileDragging, 0);
    expect(fast.doneByFinger, greaterThan(0.6));
    // 2. One fitBounds at the release, on the map's own 420 ms clock: the
    //    map view is stepped every frame for 26 frames, from the release,
    //    whatever the sheet does (100 % of its move in the sheet's last
    //    38 %).
    expect(fast.fitsAfterRelease, [const Duration(milliseconds: 420)]);
    expect(fast.fitFrames, [-1]);
    expect(fast.platformAfterRelease, List.generate(26, (i) => i));
    // 3. 420 ms (to one frame) for a slow and a fast drag alike.
    expect((slow.settleFrames * 16 - 420).abs(), lessThanOrEqualTo(16));
    expect((fast.settleFrames * 16 - 420).abs(), lessThanOrEqualTo(16));
    // 4. At the release the sheet stands still for one frame, then starts
    //    at less than half the finger's speed (9.1 against 20 px a frame).
    expect(slow.firstFramePx, 0);
    expect(fast.firstFramePx, 0);
    expect(fast.secondFramePx, lessThan(fast.fingerPxPerFrame / 2));
  });
}
