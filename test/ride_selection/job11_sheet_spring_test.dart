// Plan job 11 (owner 2026-12-22): the sheet goes to its stop as a spring
// that starts at the finger's speed: no bounce, about a quarter faster than
// the 420 ms before, the same stops.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/motion/sheet_spring.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

const _step = Duration(microseconds: 16667);
final _sheet = find.byKey(const ValueKey('select-ride-sheet'));

double _top(WidgetTester t) =>
    t.view.physicalSize.height / t.view.devicePixelRatio - v38SheetPixels(t);

/// The sheet's rectangle.
Rect _rect(WidgetTester t) => Rect.fromLTRB(
  0,
  _top(t),
  t.view.physicalSize.width / t.view.devicePixelRatio,
  t.view.physicalSize.height / t.view.devicePixelRatio,
);

/// A drag of [frames] frames of [by] points from [at]; the sheet's top in
/// every frame after the lift.
Future<List<double>> _flick(
  WidgetTester t,
  Offset at, {
  required double by,
  required int frames,
}) async {
  final g = await t.startGesture(at);
  for (var i = 0; i < frames; i++) {
    await g.moveBy(Offset(0, by), timeStamp: _step * (i + 1));
    await t.pump(_step);
  }
  final tops = [_top(t)];
  await g.up(timeStamp: _step * frames + const Duration(milliseconds: 1));
  for (var i = 0; i < 60; i++) {
    await t.pump(_step);
    tops.add(_top(t));
  }
  return tops;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
  });
  tearDown(v38UnpinClock);

  test('the spring: starts at the finger speed, never past the stop', () {
    for (final distance in [227.0, -227.0, 40.0]) {
      for (final velocity in [0.0, 600.0, 2500.0, 8000.0]) {
        final along = distance.sign * velocity;
        final curve = SheetSpringCurve(distance: distance, velocity: along);
        var last = 0.0;
        for (var i = 1; i <= 340; i++) {
          final v = curve.transform(i / 340);
          expect(v, inInclusiveRange(last - 1e-9, 1 + 1e-9));
          last = v;
        }
        final most = distance.abs() * 28.757;
        final want = velocity < most ? velocity : most;
        final first = curve.transform(1 / 3400) * distance.abs() / 0.0001;
        expect(first, closeTo(want, want * 0.02 + 15));
      }
    }
  });

  for (final from in ['list', 'title']) {
    testWidgets('$from: a flick starts at the finger speed, no standstill, '
        'no bounce, there in 560 ms', (t) async {
      await pumpV38(t);
      final r = _rect(t);
      final at = from == 'title'
          ? Offset(r.center.dx, r.top + 12)
          : Offset(r.center.dx, r.top + 150);
      // Up from MIDDLE, 10 pt a frame: 600 pt a second.
      final tops = await _flick(t, at, by: -10, frames: 8);
      final end = tops.last;
      expect(end, lessThan(r.top - 150), reason: 'at FULL');
      expect(
        tops[0] - tops[1] + tops[1] - tops[2],
        greaterThan(14),
        reason: 'goes on at once: $tops',
      );
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], lessThanOrEqualTo(tops[i - 1] + 0.01));
        expect(tops[i], greaterThanOrEqualTo(end - 0.01));
      }
      // New rider design (owner 2027-01-02): 560 ms, as in his film.
      expect(tops[36], closeTo(end, 0.5), reason: 'there in 36 frames');
      expect(_sheet, findsOneWidget);
      await v38Close(t);
    });
  }

  testWidgets('a list drag goes to the same stop as before, all speeds', (
    t,
  ) async {
    await pumpV38(t);
    final middle = _top(t);
    // (move a frame, frames) -> the stop, as Flutter's snap chooses.
    Future<double> after(double by, int frames) async {
      await v38JumpTo(t, 'middle');
      final r = _rect(t);
      final tops = await _flick(
        t,
        Offset(r.center.dx, r.top + 150),
        by: by,
        frames: frames,
      );
      return tops.last;
    }

    await v38JumpTo(t, 'high');
    final full = _top(t);
    await v38JumpTo(t, 'low');
    final low = _top(t);
    expect(full, lessThan(middle));
    expect(low, greaterThan(middle));
    expect(await after(-8, 8), closeTo(full, 1));
    expect(await after(-40, 5), closeTo(full, 1));
    expect(await after(8, 8), closeTo(low, 1));
    expect(await after(40, 4), closeTo(low, 1));
    // Slow and short: back to the nearest.
    expect(await after(-0.6, 60), closeTo(middle, 1));
    expect(await after(0.6, 60), closeTo(middle, 1));
    await v38Close(t);
  });
}
