import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Home sheet, 3 rests (owner 2026-12-07, "Keep exactly these 3"): low
/// (_sheetMinPixels), the high stop (_sheetMid2Pixels, top about 312 pt)
/// and full. Only the quality of movement changes.
abstract final class HomeSheetMotion {
  /// A release at least this fast (px/s) goes on to the next rest that way.
  static const double flingSpeed = 500;

  /// Measured from the owner's reference video (S0 README): T = 0.32 s,
  /// w = 28.75, critically damped.
  static const SpringDescription spring = SpringDescription(
    mass: 1,
    stiffness: 827,
    damping: 57.5,
  );

  /// How long a programmatic move takes (the spring is within 0.1 % then).
  static const Duration duration = Duration(milliseconds: 340);

  /// Where a released sheet goes (pure): one rest per gesture from the rest
  /// it started at ([origin]); a fling of at least [flingSpeed] goes to the
  /// next rest in its direction, a slower release to the nearest of the
  /// start rest and its neighbours. A hard fling from low stops at the
  /// middle rest, a hard fling down from full too. [velocity] is px/s,
  /// positive grows the sheet.
  static double releaseTarget(
    double offset,
    double velocity, {
    required List<double> rests,
    double? origin,
  }) => MoveraOneStopSnapGrid(
    snaps: rests,
    origin: () => origin,
    minFlingSpeed: flingSpeed,
  ).targetFor(offset, velocity);
}

/// The 3-rest grid for the Home sheet: [HomeSheetMotion.releaseTarget].
class HomeThreeStopSnapGrid implements SheetSnapGrid {
  const HomeThreeStopSnapGrid({required this.stops, required this.origin});

  final List<double> Function() stops;
  final double? Function() origin;

  double targetFor(double offset, double velocity) =>
      HomeSheetMotion.releaseTarget(
        offset,
        velocity,
        rests: stops(),
        origin: origin(),
      );

  @override
  SheetOffset getSnapOffset(
    ViewportLayout layout,
    double offset,
    double velocity,
  ) => SheetOffset.absolute(targetFor(offset, velocity));

  @override
  (SheetOffset, SheetOffset) getBoundaries(ViewportLayout layout) {
    final s = stops();
    return (
      SheetOffset.absolute(s.reduce(math.min)),
      SheetOffset.absolute(s.reduce(math.max)),
    );
  }
}

/// The spring of [HomeSheetMotion.spring] from rest to 1 as a curve, so a
/// programmatic move (animateTo takes a duration and a curve) moves like a
/// release does. Normalised so it ends exactly at 1.
class HomeSpringCurve extends Curve {
  const HomeSpringCurve();

  static final double _w = math.sqrt(
    HomeSheetMotion.spring.stiffness / HomeSheetMotion.spring.mass,
  );
  static final double _t = HomeSheetMotion.duration.inMicroseconds / 1e6;

  static double _raw(double s) => 1 - (1 + _w * s) * math.exp(-_w * s);

  @override
  double transformInternal(double t) => _raw(t * _t) / _raw(_t);
}
