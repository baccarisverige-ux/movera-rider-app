import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'package:movera_rider/shared/widgets/pull_end.dart';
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

  /// What a fully open sheet does not use of a drag up goes to its list
  /// ([PullEnd]); down, nothing is left over, as before.
  @override
  double computeOverflow(double delta, SheetMetrics metrics) =>
      delta > 0 ? super.computeOverflow(delta, metrics) : 0;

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
  MoveraSnapSheetPhysics({
    this.onLanded,
    this.haptics = true,
    this.reduceMotion,
    this.settle = settleSpring,
    this.motionThreshold = true,
  });

  /// The spring a release settles with (Home: k 827 / d 57.5).
  final SpringDescription settle;

  /// False: the sheet follows the finger from the first pixel after the
  /// drag starts (no iOS 3.5 px motion threshold; Home, 2 stops).
  final bool motionThreshold;

  /// Added once to the next drag delta (Home: the touch slop the drag
  /// recogniser swallowed, so the finger keeps its grab point).
  double _carry = 0;

  /// See [_carry].
  void carryOnce(double delta) => _carry = delta;

  @override
  double? get dragStartDistanceMotionThreshold =>
      motionThreshold ? super.dragStartDistanceMotionThreshold : null;

  /// Called exactly once when the sheet comes to rest after a USER release
  /// ([armForUserDrag]); never on programmatic moves (animateTo).
  final void Function()? onLanded;

  /// A light haptic on that landing.
  final bool haptics;

  /// True while the rider asked for reduced motion: no rubber edge, no
  /// haptic (the sheet still snaps to its stops).
  final bool Function()? reduceMotion;

  bool get _reduced => reduceMotion?.call() ?? false;

  /// Fable NO-GO 2026-12-03 (round 2): the landing (haptic + [onLanded])
  /// belongs to the ballistic run that a USER release starts, nothing else.
  /// The screen calls [armForUserDrag] on SheetDragStartNotification (where
  /// the sheet was) and [armForRelease] on SheetDragEnd/CancelNotification.
  /// smooth_sheets asks the physics for that ballistic in the same call as
  /// the notification; if it does not (a body released with its content
  /// scrolled), the arm is dropped at the next microtask. An animateTo -
  /// also one that starts while the finger is still down - never lands.
  bool _armed = false;
  double? _dragStartOffset;

  /// A user drag started (the sheet is at [offset] now). Does not arm.
  void armForUserDrag(double? offset) {
    _dragStartOffset = offset;
  }

  /// The finger is up (drag end or cancel): the ballistic asked for right
  /// now is the user's; any later one is not.
  void armForRelease() {
    _armed = true;
    scheduleMicrotask(() => _armed = false);
  }

  /// Test hook: whether a release is armed right now.
  @visibleForTesting
  bool get debugArmed => _armed;

  /// smooth_sheets' BallisticSheetActivity drops any tick whose step
  /// reports an overflow; with the rubber edge the sheet may be past its
  /// stop on purpose, so nothing is ever an overflow (as BouncingSheetPhysics).
  /// The mixin's version kept a sheet 18 px past its stop at real frame
  /// rates (each 16 ms step back was discarded).
  /// Reduce motion too: the clamped sheet never goes past a stop, and a
  /// non-zero answer would only make the ballistic drop its steps.
  ///
  /// But for a finger on the list, at the top stop: what the sheet does not
  /// use goes to the list's own pull ([PullEnd]).
  @override
  double computeOverflow(double delta, SheetMetrics metrics) =>
      PullEnd.contentDrag && delta > 0
      ? super.computeOverflow(delta, metrics)
      : 0;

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
  SpringDescription get spring => settle;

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
    if (_carry != 0) {
      delta += _carry;
      _carry = 0;
    }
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
    if (_reduced || (PullEnd.contentDrag && delta > 0 && current >= min)) {
      // Reduce motion: the plain wall, no rubber edge. At the top stop the
      // list under the finger answers instead ([PullEnd]).
      if (delta > 0) {
        next = current >= max ? current : math.min(target, max);
      } else if (delta < 0) {
        next = current <= min ? current : math.max(target, min);
      } else {
        next = current;
      }
      final r = next - current;
      _applied += r;
      return r;
    }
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
    final armed = _armed;
    _armed = false;
    if (!armed) {
      // A programmatic move (animateTo) or the follow-up ballistic call
      // after a landing: no haptic, no onLanded.
      return sim == null ? null : _LandingSimulation(sim, null);
    }
    if (sim == null) {
      // Released right on a stop. Only a landing if the sheet itself moved
      // during the drag (a body scroll that never reached the sheet is not).
      final from = _dragStartOffset;
      final moved = from == null || (metrics.offset - from).abs() > 0.5;
      _land(haptic: moved);
      return null;
    }
    return _LandingSimulation(sim, () => _land(haptic: true));
  }

  void _land({required bool haptic}) {
    _dragStartOffset = null;
    if (haptic && haptics && !_reduced) HapticFeedback.lightImpact();
    onLanded?.call();
  }
}

class _LandingSimulation extends Simulation {
  _LandingSimulation(this._inner, this._onDone)
    : _end = _inner.x(60),
      super(tolerance: _inner.tolerance);

  final Simulation _inner;
  final double _end;
  final void Function()? _onDone;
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
      _onDone?.call();
    }
    return done;
  }
}

/// job-rider-sheet-drag (owner 2026-12-04 "it gets stuck", Apple Maps /
/// Uber feel): where a released sheet goes.
///
/// smooth_sheets' own grid picks the neighbours of the stop NEAREST to the
/// sheet, not of the sheet itself: a sheet released between full and mid,
/// a bit closer to mid, with a downward fling went past mid to the low stop.
/// Here the release keeps its momentum: the sheet's position is projected
/// [projection] seconds ahead at the release speed, and it glides to the
/// stop nearest to that point. A fling of at least [minFlingSpeed] px/s
/// always reaches at least the next stop in its direction; a slow release
/// goes to the nearest stop.
class MoveraSnapGrid implements SheetSnapGrid {
  const MoveraSnapGrid({
    required this.snaps,
    this.minFlingSpeed = 500,
    this.projection = 0.1,
  });

  final List<double> snaps;
  final double minFlingSpeed;
  final double projection;

  List<double> get _sorted => [...snaps]..sort();

  @override
  SheetOffset getSnapOffset(
    ViewportLayout layout,
    double offset,
    double velocity,
  ) => SheetOffset.absolute(targetFor(offset, velocity));

  /// The stop a release at [offset] with [velocity] (px/s, positive grows
  /// the sheet) lands on. Rider job 3: the trip camera starts for it at the
  /// release.
  double targetFor(double offset, double velocity) {
    final s = _sorted;
    if (offset <= s.first) return s.first;
    if (offset >= s.last) return s.last;
    double nearestTo(double y) =>
        s.reduce((a, b) => (a - y).abs() <= (b - y).abs() ? a : b);
    if (velocity.abs() < minFlingSpeed) return nearestTo(offset);
    final projected = offset + velocity * projection;
    var target = nearestTo(projected);
    if (velocity > 0 && target <= offset) {
      target = s.firstWhere((v) => v > offset, orElse: () => s.last);
    } else if (velocity < 0 && target >= offset) {
      target = s.lastWhere((v) => v < offset, orElse: () => s.first);
    }
    return target;
  }

  @override
  (SheetOffset, SheetOffset) getBoundaries(ViewportLayout layout) {
    final s = _sorted;
    return (SheetOffset.absolute(s.first), SheetOffset.absolute(s.last));
  }
}

/// Home sheet v3e (owner-approved 2026-12-04, step 1 motion): one stop per
/// gesture. A release goes to the next stop up, the next stop down, or back
/// to the stop the drag began at, never further, whatever the speed or how
/// far the finger went.
///
/// [origin] is the stop the gesture began at (Home records it on
/// SheetDragStartNotification; a finger that catches a gliding sheet keeps
/// the stop that glide started from). A fling of at least [minFlingSpeed]
/// px/s goes to the nearest of those stops in its direction; a slow release
/// goes to the nearest of them.
///
/// [MoveraSnapGrid] (search and trip sheets) is unchanged.
class MoveraOneStopSnapGrid implements SheetSnapGrid {
  const MoveraOneStopSnapGrid({
    required this.snaps,
    required this.origin,
    this.minFlingSpeed = 500,
  });

  final List<double> snaps;

  /// The stop the current gesture began at; null: the stop nearest to the
  /// release.
  final double? Function() origin;
  final double minFlingSpeed;

  List<double> get _sorted => [...snaps]..sort();

  @override
  SheetOffset getSnapOffset(
    ViewportLayout layout,
    double offset,
    double velocity,
  ) => SheetOffset.absolute(targetFor(offset, velocity));

  /// The stop a release at [offset] with [velocity] (px/s, positive grows
  /// the sheet) lands on.
  double targetFor(double offset, double velocity) {
    final s = _sorted;
    double nearest(List<double> list, double y) =>
        list.reduce((a, b) => (a - y).abs() <= (b - y).abs() ? a : b);
    final start = origin() ?? offset;
    final i = s.indexOf(nearest(s, start));
    final reach = <double>[
      s[math.max(0, i - 1)],
      s[i],
      s[math.min(s.length - 1, i + 1)],
    ];
    if (velocity >= minFlingSpeed) {
      return reach.firstWhere((v) => v > offset + 0.5, orElse: () => reach[2]);
    }
    if (velocity <= -minFlingSpeed) {
      return reach.lastWhere((v) => v < offset - 0.5, orElse: () => reach[0]);
    }
    return nearest(reach, offset);
  }

  @override
  (SheetOffset, SheetOffset) getBoundaries(ViewportLayout layout) {
    final s = _sorted;
    return (SheetOffset.absolute(s.first), SheetOffset.absolute(s.last));
  }
}
