part of 'select_ride.dart';

/// CHOOSE-RIDE-REDESIGN 4: the pill and a 6 pt gap after it; the gap
/// closes with the pill (never wider than what is left of it), so the
/// description slides all the way into the pill's place.
class _BadgeGap extends SingleChildRenderObjectWidget {
  const _BadgeGap({required super.child});

  static const double gap = 6;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBadgeGap();
}

class _RenderBadgeGap extends RenderProxyBox {
  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    final width = child.size.width;
    size = constraints.constrain(
      Size(width + math.min(_BadgeGap.gap, width), child.size.height),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final w = child?.getMinIntrinsicWidth(height) ?? 0;
    return w + math.min(_BadgeGap.gap, w);
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final w = child?.getMaxIntrinsicWidth(height) ?? 0;
    return w + math.min(_BadgeGap.gap, w);
  }
}
