import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Job 15 (Fable, 2026-12-22): [first] with [second] under it, [gap] apart,
/// at the top of a scrolling page. When [fold] (the height that is visible
/// above the pinned button) would cut [second] in two, [second] starts at
/// the fold instead: fully visible or fully scrolled away, never cut.
/// [fold] null: always [gap] apart.
class NeverCutColumn extends MultiChildRenderObjectWidget {
  NeverCutColumn({
    super.key,
    required Widget first,
    required Widget second,
    required this.gap,
    this.fold,
  }) : super(children: [first, second]);

  final double gap;
  final double? fold;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNeverCut(gap, fold);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderNeverCut).update(gap, fold);
  }
}

class _Data extends ContainerBoxParentData<RenderBox> {}

class _RenderNeverCut extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Data>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  _RenderNeverCut(this._gap, this._fold);

  double _gap;
  double? _fold;

  void update(double gap, double? fold) {
    if (gap == _gap && fold == _fold) return;
    _gap = gap;
    _fold = fold;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Data) child.parentData = _Data();
  }

  double _secondTop(double first, double second) {
    final top = first + _gap;
    final fold = _fold;
    final cut = fold != null && top < fold && top + second > fold;
    return cut ? fold : top;
  }

  double _height(double Function(RenderBox child) heightOf) {
    final second = heightOf(lastChild!);
    return _secondTop(heightOf(firstChild!), second) + second;
  }

  BoxConstraints _inner(BoxConstraints c) =>
      BoxConstraints.tightFor(width: c.maxWidth);

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    firstChild!.getMinIntrinsicWidth(height),
    lastChild!.getMinIntrinsicWidth(height),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    firstChild!.getMaxIntrinsicWidth(height),
    lastChild!.getMaxIntrinsicWidth(height),
  );

  @override
  double computeMinIntrinsicHeight(double width) =>
      _height((child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _height((child) => child.getMaxIntrinsicHeight(width));

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    Size(
      constraints.maxWidth,
      _height((child) => child.getDryLayout(_inner(constraints)).height),
    ),
  );

  @override
  void performLayout() {
    final inner = _inner(constraints);
    final first = firstChild!..layout(inner, parentUsesSize: true);
    final second = lastChild!..layout(inner, parentUsesSize: true);
    final top = _secondTop(first.size.height, second.size.height);
    (first.parentData! as _Data).offset = Offset.zero;
    (second.parentData! as _Data).offset = Offset(0, top);
    size = constraints.constrain(
      Size(constraints.maxWidth, top + second.size.height),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
