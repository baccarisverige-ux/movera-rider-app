import 'package:flutter/widgets.dart';

/// job-rider-sheet-drag (owner 2026-12-03): a value that follows a sheet
/// (any [Listenable], e.g. a `SheetController`) as an [Animation], so a
/// [FadeTransition] can fade content with the sheet by repainting only -
/// no widget rebuild per drag frame.
class SheetDrivenValue extends Animation<double> {
  SheetDrivenValue(this._sheet, this._compute);

  final Listenable _sheet;
  final double Function() _compute;

  @override
  double get value => _compute().clamp(0.0, 1.0);

  @override
  AnimationStatus get status => AnimationStatus.forward;

  @override
  void addListener(VoidCallback listener) => _sheet.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _sheet.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) {}

  @override
  void removeStatusListener(AnimationStatusListener listener) {}
}

/// Slides [child] by `distance * (1 - value)` px vertically as [value]
/// moves; only this small transform rebuilds, [child] is kept.
class SheetDrivenShift extends AnimatedWidget {
  const SheetDrivenShift({
    super.key,
    required Animation<double> value,
    required this.distance,
    required this.child,
  }) : super(listenable: value);

  final double distance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    return Transform.translate(
      offset: Offset(0, distance * (1 - t)),
      child: child,
    );
  }
}
