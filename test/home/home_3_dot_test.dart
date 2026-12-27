// Owner 2026-12-27 (APPROVED-home-3-sheet-down, "Ok"): the own-place dot and
// its circle in the owner's blue (59,108,232); the circle has a soft edge and
// no line. Red before: blue #3484F6 and a thin 67 % line round the circle.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/rider_position_dot.dart';

const _ground = Color(0xFFFAFAF8);

void main() {
  test('dot and circle: the owner\'s blue, a soft edge, no line', () async {
    const side = 160.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(const Rect.fromLTWH(0, 0, side, side), Paint()..color = _ground);
    const c = Offset(side / 2, side / 2);
    RiderPositionDot.paintCircle(canvas, 0, c);
    RiderPositionDot.paintPin(canvas, 0, c);
    final image = await recorder.endRecording().toImage(
      side.toInt(),
      side.toInt(),
    );
    final data = (await image.toByteData())!;
    (int, int, int) at(double x, double y) {
      final i = (y.floor() * side.toInt() + x.floor()) * 4;
      return (data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
    }

    // The share of blue in a pixel, read on the red channel.
    double blue(double dx) {
      final (r, _, _) = at(c.dx + dx, c.dy);
      return (250 - r) / (250 - 59);
    }

    expect(at(c.dx, c.dy), (59, 108, 232));
    final inside = blue(40);
    expect(inside, closeTo(0.19, 0.03));
    final r = RiderPositionDot.circleFar;
    // No line: at the edge never more blue than inside.
    for (var d = r - 3; d <= r + 3; d += 0.5) {
      expect(blue(d), lessThanOrEqualTo(inside + 0.01), reason: 'at $d');
    }
    // A soft edge: half way at the radius, fading over a few points, gone
    // well outside.
    expect(blue(r - 0.5), inExclusiveRange(0.03, inside - 0.02));
    expect(blue(r + 0.5), greaterThan(0.005));
    expect(blue(r + 6), lessThan(0.01));
  });
}
