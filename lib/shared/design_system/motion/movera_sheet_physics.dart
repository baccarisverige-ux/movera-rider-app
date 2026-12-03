import 'dart:math' as math;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'package:smooth_sheets/smooth_sheets.dart';

/// Owner 2026-11-24 (iPhone): a sheet never moves past its top or bottom
/// stop, so nothing slides under the status bar and no band opens under the
/// bottom navigation.
///
/// Like [ClampingSheetPhysics], plus a guard for smooth_sheets 1.2.0: on a
/// drag over scrollable content, `_applyScrollOffset` (scrollable.dart) may
/// ask the physics twice in one move event before it updates the sheet's
/// offset. Both answers were measured from the same old offset, so the
/// sheet overshot its top by the rest of that event and could stay there.
/// Here the second ask is measured from where the first one left the sheet.
class MoveraSheetPhysics extends SheetPhysics with SheetPhysicsMixin {
  MoveraSheetPhysics();

  int? _metricsId;
  double _baseOffset = 0;
  double _applied = 0;

  @override
  double applyPhysicsToOffset(double delta, SheetMetrics metrics) {
    final id = identityHashCode(metrics);
    final double current;
    if (id == _metricsId && metrics.offset == _baseOffset) {
      // Same event, offset not yet updated: continue from the first answer.
      current = _baseOffset + _applied;
    } else {
      _metricsId = id;
      _baseOffset = metrics.offset;
      _applied = 0;
      current = metrics.offset;
    }
    final double result;
    if (delta > 0) {
      result = math.max(
        0.0,
        math.min(metrics.maxOffset, current + delta) - current,
      );
    } else if (delta < 0) {
      result = math.min(
        0.0,
        math.max(metrics.minOffset, current + delta) - current,
      );
    } else {
      result = 0;
    }
    _applied += result;
    return result;
  }
}

/// Owner 2026-12-03 ("Yes, fix all", job-rider-sheet-drag): the SEARCH and
/// TRIP sheets follow the finger 1:1, snap with a quick critically damped
/// spring (about 0.3 s, no creeping tail), give a light haptic when they
/// land, and have a soft rubber edge of at most [rubberExtent] px at the top
/// and bottom stop instead of a dead wall. Fling speed vs nearest stop comes
/// from the snap grid (`SheetSnapGrid(minFlingSpeed: 500)`).
///
/// The rubber edge stays inside the 64 px the sheets keep free under the top
/// bar, so the sheet still never goes under the status bar; each screen pads
/// its sheet content by [contentPad] px so no band opens under it.
class MoveraSnapSheetPhysics extends SheetPhysics with SheetPhysicsMixin {
  MoveraSnapSheetPhysics({this.onLanded, this.haptics = true});

  /// Called once each time the sheet comes to rest on a stop after a
  /// release (not on every drag frame).
  final void Function()? onLanded;

  /// A light haptic on landing.
  final bool haptics;

  /// The furthest the sheet goes past its top or bottom stop.
  static const double rubberExtent = 18;

  /// White room under the sheet content that covers the rubber edge.
  static const double contentPad = 24;

  /// Critically damped (damping = 2 * sqrt(k * m)): lands in ~0.3 s.
  static const SpringDescription settleSpring = SpringDescription(
    mass: 1,
    stiffness: 1024,
    damping: 64,
  );

  @override
  SpringDescription get spring => settleSpring;

  int? _metricsId;
  double _baseOffset = 0;
  double _applied = 0;

  static double _rubber(double overflow, double push) {
    // overflow = E * (1 - e^(-x / E)); add the finger's push to x.
    const e = rubberExtent;
    final o = overflow.clamp(0.0, e - 0.001);
    final x = -e * math.log(1 - o / e);
    return e * (1 - math.exp(-(x + push) / e));
  }

  @override
  double applyPhysicsToOffset(double delta, SheetMetrics metrics) {
    // Same stale-offset guard as [MoveraSheetPhysics].
    final id = identityHashCode(metrics);
    final double current;
    if (id == _metricsId && metrics.offset == _baseOffset) {
      current = _baseOffset + _applied;
    } else {
      _metricsId = id;
      _baseOffset = metrics.offset;
      _applied = 0;
      current = metrics.offset;
    }
    final max = metrics.maxOffset;
    final min = metrics.minOffset;
    final target = current + delta;
    double next;
    if (delta > 0) {
      if (target <= max) {
        next = target;
      } else {
        final inside = math.max(0.0, max - current);
        final over = math.max(0.0, current - max);
        next = max + _rubber(over, delta - inside);
      }
    } else if (delta < 0) {
      if (target >= min) {
        next = target;
      } else {
        final inside = math.max(0.0, current - min);
        final over = math.max(0.0, min - current);
        next = min - _rubber(over, -delta - inside);
      }
    } else {
      next = current;
    }
    final result = next - current;
    _applied += result;
    return result;
  }

  @override
  Simulation? createBallisticSimulation(
    double velocity,
    SheetMetrics metrics,
    SheetSnapGrid snapGrid,
  ) {
    final sim = super.createBallisticSimulation(velocity, metrics, snapGrid);
    if (sim == null) {
      // Released right on a stop: it has landed already.
      _land();
      return null;
    }
    return _LandingSimulation(sim, _land);
  }

  void _land() {
    if (haptics) HapticFeedback.lightImpact();
    onLanded?.call();
  }
}

class _LandingSimulation extends Simulation {
  _LandingSimulation(this._inner, this._onDone)
    : _end = _inner.x(60),
      super(tolerance: _inner.tolerance);

  final Simulation _inner;
  final double _end;
  final void Function() _onDone;
  bool _landed = false;

  /// Within half a pixel and nearly still: the eye sees it at rest, so it
  /// lands there (no sub-pixel creep, the haptic comes on time).
  bool _near(double time) =>
      (_inner.x(time) - _end).abs() < 0.5 && _inner.dx(time).abs() < 30;

  @override
  double x(double time) => _near(time) ? _end : _inner.x(time);

  @override
  double dx(double time) => _near(time) ? 0 : _inner.dx(time);

  @override
  bool isDone(double time) {
    final done = _near(time) || _inner.isDone(time);
    if (done && !_landed) {
      _landed = true;
      _onDone();
    }
    return done;
  }
}
