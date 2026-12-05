import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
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
    this.beforeMove,
  }) : _controller = controller,
       _minPixels = minPixels,
       _midPixels = midPixels,
       _mid2Pixels = mid2Pixels,
       _fullPixels = fullPixels;

  final SheetController _controller;
  final double Function() _minPixels;
  final double Function() _midPixels;
  final double Function()? _mid2Pixels;
  final double Function()? _fullPixels;

  /// Called before every programmatic move (v3e: it ends a held glide, so
  /// the move wins).
  final VoidCallback? beforeMove;

  /// The sheet's stops, low to full.
  List<double> get stops => [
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
    Duration duration = MoveraDurations.large,
    Curve curve = MoveraCurves.open,
  }) async {
    if (!_controller.hasClient) return;
    beforeMove?.call();
    await _controller.animateTo(target, duration: duration, curve: curve);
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
        unawaited(
          animateTo(
            SheetOffset.absolute(stop),
            duration: MoveraDurations.large,
          ),
        );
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
        unawaited(
          animateTo(
            SheetOffset.absolute(stop),
            duration: MoveraDurations.large,
          ),
        );
        return;
      }
    }
  }

  void dispose() {}
}
