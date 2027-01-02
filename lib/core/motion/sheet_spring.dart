import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Plan job 11: a sheet's way to its stop as a spring without a bounce that
/// starts at the finger's speed. The spring is Home's (stiffness 827,
/// damping 57.5, mass 1): 99.9 % there after about 0.32 s.
class SheetSpringCurve extends Curve {
  /// [distance] to the stop and [velocity] in points a second, both with
  /// the same sign rule (up: positive).
  ///
  /// [rate] (per second) and [length] are another spring than Home's.
  SheetSpringCurve({
    required double distance,
    required double velocity,
    double? rate,
    Duration length = duration,
  }) : _w = rate ?? _home,
       _whole = length.inMicroseconds / Duration.microsecondsPerSecond,
       _start = distance == 0
           ? 0
           // Never faster than the spring can stop: it would shoot past. A
           // finger that went the other way turns softly, not far.
           : (velocity / distance).clamp(-(rate ?? _home), rate ?? _home);

  static final double _home = math.sqrt(827);
  final double _w;
  final double _whole;

  /// The spring [rate] of a soft sheet, as far as Home's for a finger that is
  /// faster than it over the little way that is left: so the sheet goes on at
  /// the finger's speed and still never shoots past.
  static double rateFor({
    required double rate,
    required double distance,
    required double velocity,
  }) => distance == 0
      ? rate
      : (velocity / distance).clamp(rate, math.max(rate, _home));

  /// The whole way takes this long.
  static const Duration duration = Duration(milliseconds: 340);

  /// The speed at the start, as shares of the way a second.
  final double _start;

  double _raw(double s) => 1 - (1 + (_w - _start) * s) * math.exp(-_w * s);

  @override
  double transformInternal(double t) {
    return _raw(t * _whole) / _raw(_whole);
  }
}
