import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/maps/sheet_map_rule.dart';

/// Plan job 18 (owner 2026-12-22: the Google logo on every map screen, just
/// above the sheet, one part with it): a map under a sheet.
///
/// [covered] says how many points of the map box's lower edge are covered
/// now; [sheet] tells when that changes. The map gets that as its padding,
/// the same at top and bottom, so the map itself never moves by it. A sheet
/// over more than about half the box: the box goes up with the sheet
/// ([SheetMapRule]), unless [mayLift] is false (a still pin reads the ground
/// under it): then the padding stops there.
class LogoOverSheet extends StatelessWidget {
  const LogoOverSheet({
    super.key,
    required this.height,
    required this.sheet,
    required this.covered,
    required this.builder,
    this.mayLift = true,
  });

  /// The map box's height.
  final double height;
  final Listenable sheet;
  final double Function() covered;
  final bool mayLift;
  final Widget Function(BuildContext context, EdgeInsets padding) builder;

  /// How far the box stands up for [covered] points in a box [height] high.
  /// A camera fit takes this off the bottom and adds it to the top: then
  /// the route stands on the screen where it stood without it.
  static double lift(double covered, double height) =>
      SheetMapRule.lift(math.max(0, covered), room: height);

  /// The logo's padding for the same.
  static double padding(double covered, double height, {bool mayLift = true}) {
    final up = mayLift ? lift(covered, height) : 0.0;
    final most = math.max(0.0, (height - SheetMapRule.minRoom) / 2);
    return (math.max(0.0, covered) - up).clamp(0.0, most);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: sheet,
    builder: (context, _) {
      final px = MediaQuery.devicePixelRatioOf(context);
      final now = covered();
      final pad =
          (padding(now, height, mayLift: mayLift) * px).roundToDouble() / px;
      return Transform.translate(
        offset: Offset(0, mayLift ? -lift(now, height) : 0),
        child: builder(context, EdgeInsets.symmetric(vertical: pad)),
      );
    },
  );
}

/// Writes the height of [child] into [height] after each layout: for a card
/// over the map whose height only its content knows.
class CoverHeight extends SingleChildRenderObjectWidget {
  const CoverHeight({super.key, required this.height, required super.child});

  final ValueNotifier<double> height;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCoverHeight(height);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) => (renderObject as _RenderCoverHeight).height = height;
}

class _RenderCoverHeight extends RenderProxyBox {
  _RenderCoverHeight(this.height);

  ValueNotifier<double> height;

  @override
  void performLayout() {
    super.performLayout();
    final now = size.height;
    if (height.value == now) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) height.value = now;
    });
  }
}
