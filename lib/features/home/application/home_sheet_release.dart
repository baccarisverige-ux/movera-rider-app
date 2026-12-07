import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Home sheet, 2 stops (owner 2026-12-06, "Yes, 2 stops"; Fable plan with
/// the correction "stops = MIDDLE + FULL"): the sheet rests only at today's
/// middle stop and at full. Only the quality of movement changes.
abstract final class HomeSheetMotion {
  /// A release at least this fast (px/s) goes in its own direction.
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

  /// p: 0 at the middle stop, 1 at full (not clamped).
  static double progress(double offset, double middle, double full) {
    final span = full - middle;
    if (span <= 0) return offset >= full ? 1 : 0;
    return (offset - middle) / span;
  }

  /// Where a released sheet goes (pure). [velocity] is px/s, positive grows
  /// the sheet. A fling of at least [flingSpeed] goes in its direction
  /// (middle <-> full in one fling, a hard fling down from full stops at
  /// middle); a slower release goes to full from p >= 0.5, else middle.
  static double releaseTarget(
    double offset,
    double velocity, {
    required double middle,
    required double full,
  }) {
    if (velocity >= flingSpeed) return full;
    if (velocity <= -flingSpeed) return middle;
    return progress(offset, middle, full) >= 0.5 ? full : middle;
  }

  /// Whether the sheet counts as open (the white wash, back lowers it):
  /// past half way to full.
  static bool isOpen(double offset, double middle, double full) =>
      progress(offset, middle, full) > 0.5;
}

/// The 2-stop grid for the Home sheet: [HomeSheetMotion.releaseTarget].
class HomeTwoStopSnapGrid implements SheetSnapGrid {
  const HomeTwoStopSnapGrid({required this.middle, required this.full});

  final double Function() middle;
  final double Function() full;

  double targetFor(double offset, double velocity) =>
      HomeSheetMotion.releaseTarget(
        offset,
        velocity,
        middle: middle(),
        full: full(),
      );

  @override
  SheetOffset getSnapOffset(
    ViewportLayout layout,
    double offset,
    double velocity,
  ) => SheetOffset.absolute(targetFor(offset, velocity));

  @override
  (SheetOffset, SheetOffset) getBoundaries(ViewportLayout layout) {
    final lo = math.min(middle(), full());
    final hi = math.max(middle(), full());
    return (SheetOffset.absolute(lo), SheetOffset.absolute(hi));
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
