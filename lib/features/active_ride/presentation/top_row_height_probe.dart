import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// M18: reports the height of the screen's top row (the Safety Kit button
/// grows with the text) after each layout that changes it, so a banner drawn
/// in another layer can stand under it.
class TopRowHeightProbe extends SingleChildRenderObjectWidget {
  const TopRowHeightProbe({
    super.key,
    required this.onHeight,
    required super.child,
  });

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderTopRowHeightProbe(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderTopRowHeightProbe renderObject,
  ) => renderObject.onHeight = onHeight;
}

class RenderTopRowHeightProbe extends RenderProxyBox {
  RenderTopRowHeightProbe(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    SchedulerBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
