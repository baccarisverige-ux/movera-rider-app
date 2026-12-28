import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

/// Owner 2026-11-24 (iPhone): no screen may bounce past its edge. iOS scroll
/// views bounce by default, which pulled content away from the screen top and
/// opened an empty band under the bottom navigation. Every scroll view in the
/// app clamps at its edges on every platform.
///
/// Owner 2026-12-25: at the bottom end [PullEnd] answers a further pull; the
/// position still never passes the edge, and the top is as before.
class MoveraScrollBehavior extends MaterialScrollBehavior {
  const MoveraScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final shown = super.buildOverscrollIndicator(context, child, details);
    if (axisDirectionToAxis(details.direction) == Axis.horizontal) return shown;
    if (context case StatefulElement(state: final ScrollableState scrollable)) {
      return PullEnd(
        scrollable: scrollable,
        direction: details.direction,
        child: shown,
      );
    }
    return shown;
  }
}
