// The small globe beside the Google logo (owner 2026-12-23, decisions 171 to
// 179): it turns slowly all the time, and stands still with reduce motion, in
// the background, under another screen and when told to.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';

void main() {
  SmallGlobeState globe(WidgetTester t) =>
      t.state<SmallGlobeState>(find.byType(SmallGlobe, skipOffstage: false));

  testWidgets('turns one round in about 26 seconds, without a build', (
    tester,
  ) async {
    await tester.pumpWidget(const Center(child: SmallGlobe()));
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(SmallGlobe),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter;
    var builds = 0;
    debugOnRebuildDirtyWidget = (_, _) => builds++;
    await tester.pump(const Duration(seconds: 13));
    debugOnRebuildDirtyWidget = null;
    expect(globe(tester).turned, closeTo(182, 3));
    expect(builds, 0);
    expect((painter! as SmallGlobePainter).turn.value, globe(tester).turned);
  });

  testWidgets('stands still with reduce motion', (tester) async {
    Widget app(bool still) => MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: const Center(child: SmallGlobe()),
    );
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(seconds: 2));
    expect(globe(tester).turned, 0);
    expect(globe(tester).turning, isFalse);
    await tester.pumpWidget(app(false));
    expect(globe(tester).turning, isTrue);
  });

  testWidgets('stands still in the background, turns again in front', (
    tester,
  ) async {
    await tester.pumpWidget(const Center(child: SmallGlobe()));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
      expect(globe(tester).turning, isFalse, reason: '$s');
    }
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(globe(tester).turning, isTrue);
  });

  testWidgets('stands still under another screen and when told to', (
    tester,
  ) async {
    final still = ValueNotifier(false);
    addTearDown(still.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: SmallGlobe(still: still)),
      ),
    );
    expect(globe(tester).turning, isTrue);
    still.value = true;
    expect(globe(tester).turning, isFalse);
    still.value = false;
    expect(globe(tester).turning, isTrue);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('over')),
          ),
        );
    await tester.pumpAndSettle();
    expect(globe(tester).turning, isFalse);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(globe(tester).turning, isTrue);
  });

  test('the land is never the whole Earth and never gone, at any turn', () {
    // A coast cut wrongly at the edge fills everything (seen at 80 degrees).
    for (var turn = 0.0; turn < 360; turn += .7) {
      final path = SmallGlobePainter.landPath(turn);
      var inside = 0, all = 0;
      for (var x = 6.0; x < 96; x += 6) {
        for (var y = 6.0; y < 96; y += 6) {
          if ((Offset(x, y) - const Offset(50, 50)).distance > 44) continue;
          all++;
          if (path.contains(Offset(x, y))) inside++;
        }
      }
      expect(inside / all, inInclusiveRange(.08, .62), reason: 'turn $turn');
    }
  });

  test('one picture of the globe is light work', () {
    final watch = Stopwatch()..start();
    const count = 400;
    for (var i = 0; i < count; i++) {
      final recorder = ui.PictureRecorder();
      SmallGlobePainter(
        AlwaysStoppedAnimation(i * .9),
      ).paint(Canvas(recorder), const Size.square(SmallGlobe.pictureSize));
      recorder.endRecording().dispose();
    }
    final each = watch.elapsedMicroseconds / count;
    debugPrint('one picture: ${each.toStringAsFixed(0)} microseconds');
    // 20 a second: 4 ms each would be 8 % of the time, in a debug build.
    expect(each, lessThan(4000));
  });
}
