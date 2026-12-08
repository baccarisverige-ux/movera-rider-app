import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/application/home_sheet_release.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Owns Home sheet motion.
///
/// Home sheet v3e (owner-approved 2026-12-04): the sheet never moves by
/// itself; the 3-second idle close is gone. It moves only for the rider's
/// gesture, the grab line ([toggle]) and Home's own programmatic moves.
///
/// Presentation state remains in Home; this controller only centralizes the
/// sheet mechanics so route/address/map behavior is not coupled to them.
class HomeSheetController {
  HomeSheetController({
    required SheetController controller,
    required double Function() minPixels,
    required double Function() midPixels,
    double Function()? mid2Pixels,
    double Function()? fullPixels,
    double? Function()? lowPixels,
    this.beforeMove,
    this.reduceMotion,
  }) : _controller = controller,
       _minPixels = minPixels,
       _midPixels = midPixels,
       _mid2Pixels = mid2Pixels,
       _fullPixels = fullPixels,
       _lowPixels = lowPixels;

  final SheetController _controller;
  final double Function() _minPixels;
  final double Function() _midPixels;
  final double Function()? _mid2Pixels;
  final double Function()? _fullPixels;
  final double? Function()? _lowPixels;

  /// Called before every programmatic move (v3e: it ends a held glide, so
  /// the move wins).
  final VoidCallback? beforeMove;

  /// True while the rider asked for reduced motion: a programmatic move
  /// jumps (1 ms) instead of springing.
  final bool Function()? reduceMotion;

  /// The sheet's rests. APPLEBAR 1.3 (owner 2026-12-08, "Only 2 stops"):
  /// the down stop (sized from its content) and full. Without a full
  /// height (older callers) the middle stop is the top rest.
  ///
  /// HOME-LOW-STOP-TUCK (owner 2026-12-08): plus the LOW stop below it
  /// (grab line + "Where to?"), when Home has measured one lower than the
  /// down stop. The down stop is the MIDDLE one; [close] goes there.
  List<double> get stops => [
    if (_low case final low? when low < _minPixels() - 1.5) low,
    _minPixels(),
    if (_fullPixels != null) _fullPixels() else _midPixels(),
  ];

  double? get _low => _lowPixels?.call();

  /// Unused since the 2 stops (kept under Rule 21): #766's three rests,
  /// low, the high stop (top about 312 pt) and full.
  List<double> get threeRestStops => [
    _minPixels(),
    if (_mid2Pixels != null) _mid2Pixels() else _midPixels(),
    if (_fullPixels != null) _fullPixels(),
  ];

  /// Unused since the 3 rests (kept under Rule 21): the old four stops,
  /// low, middle, high and full.
  List<double> get legacyStops => [
    _minPixels(),
    _midPixels(),
    if (_mid2Pixels != null) _mid2Pixels(),
    if (_fullPixels != null) _fullPixels(),
  ];

  bool get isAtMiddle {
    if (!_controller.hasClient) return false;
    final offset = _controller.metrics?.offset;
    if (offset == null) return false;
    return (offset - _midPixels()).abs() <= 1.5;
  }

  Future<void> animateTo(
    SheetOffset target, {
    Duration duration = HomeSheetMotion.duration,
    Curve curve = const HomeSpringCurve(),
  }) async {
    if (!_controller.hasClient) return;
    beforeMove?.call();
    final reduced = reduceMotion?.call() ?? false;
    await _controller.animateTo(
      target,
      duration: reduced ? const Duration(milliseconds: 1) : duration,
      curve: reduced ? Curves.linear : curve,
    );
  }

  Future<void> open() => animateTo(const SheetOffset(1));

  void close() {
    unawaited(animateTo(SheetOffset.absolute(_minPixels())));
  }

  /// Whether the sheet rests at its top stop.
  bool get isAtTop {
    if (!_controller.hasClient) return false;
    final offset = _controller.metrics?.offset;
    if (offset == null) return false;
    return offset >= stops.last - 1.5;
  }

  /// Down one stop (v3e step 3: the screen reader's way down from full).
  void stepDown() {
    final min = _minPixels();
    final offset = _controller.hasClient
        ? (_controller.metrics?.offset ?? min)
        : min;
    for (final stop in stops.reversed) {
      if (stop < offset - 1.5) {
        unawaited(animateTo(SheetOffset.absolute(stop)));
        return;
      }
    }
  }

  /// The grab line: up one stop. At the top stop it does nothing.
  void toggle() {
    final min = _minPixels();
    final offset = _controller.hasClient
        ? (_controller.metrics?.offset ?? min)
        : min;
    for (final stop in stops) {
      if (stop > offset + 1.5) {
        unawaited(animateTo(SheetOffset.absolute(stop)));
        return;
      }
    }
  }

  void dispose() {}
}
