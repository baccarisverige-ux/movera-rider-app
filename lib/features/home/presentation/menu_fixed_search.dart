import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

enum MenuSlot { head, body, field, back }

/// The menu's page inside its scroll view, with the one Where to field and
/// the one back arrow over it (owner 2026-12-25, menu-search-fixed-1.mp4):
/// the field goes up with the page, stops beside the arrow and stays there;
/// the rest slides under a light top. All of it follows the scroll itself,
/// nothing runs on a clock, and at the start the page looks as before.
class MenuFixedSearch
    extends SlottedMultiChildRenderObjectWidget<MenuSlot, RenderBox> {
  const MenuFixedSearch({
    super.key,
    required this.head,
    required this.body,
    required this.field,
    required this.back,
    required this.inset,
    required this.restInBody,
  });

  /// The back arrow's room and the name.
  final Widget head;

  /// The city and the cards, with an empty room where [field] rests.
  final Widget body;
  final Widget field;
  final Widget back;

  /// The phone's own bar over the page.
  final double inset;

  /// Where [field] rests in a [body] this wide.
  final double Function(double width) restInBody;

  /// The field at rest and fixed.
  static const double restHeight = 176 / 3;
  static const double fixedHeight = 50;
  static const double fixedStart = 41.5;

  /// The fixed field's top under the phone's bar.
  static const double fixedTop = 3.5;

  /// The scroll before the stop in which the field takes its fixed size.
  static const double changeWay = 65.5;

  /// The light top's lower edge under the phone's bar.
  static const double lightEnd = 67;

  @override
  Iterable<MenuSlot> get slots => MenuSlot.values;

  @override
  Widget childForSlot(MenuSlot slot) => switch (slot) {
    MenuSlot.head => head,
    MenuSlot.body => body,
    MenuSlot.field => field,
    MenuSlot.back => back,
  };

  @override
  RenderMenuFixedSearch createRenderObject(BuildContext context) =>
      RenderMenuFixedSearch(
        position: Scrollable.maybeOf(context)?.position,
        pull: PullEnd.lookOf(context),
        inset: inset,
        restInBody: restInBody,
        direction: Directionality.of(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMenuFixedSearch renderObject,
  ) => renderObject
    ..position = Scrollable.maybeOf(context)?.position
    ..pull = PullEnd.lookOf(context)
    ..inset = inset
    ..restInBody = restInBody
    ..direction = Directionality.of(context);
}

class RenderMenuFixedSearch extends RenderBox
    with SlottedContainerRenderObjectMixin<MenuSlot, RenderBox>
    implements RenderAbstractViewport {
  RenderMenuFixedSearch({
    required ScrollPosition? position,
    required PullEndLook? pull,
    required double inset,
    required double Function(double width) restInBody,
    required TextDirection direction,
  }) : _position = position,
       _pull = pull,
       _inset = inset,
       _restInBody = restInBody,
       _direction = direction;

  ScrollPosition? _position;
  set position(ScrollPosition? value) {
    if (value == _position) return;
    if (attached) {
      _position?.removeListener(markNeedsLayout);
      value?.addListener(markNeedsLayout);
    }
    _position = value;
    markNeedsLayout();
  }

  /// The content pulled up at its end ([PullEnd]): the top stands still.
  PullEndLook? _pull;
  set pull(PullEndLook? value) {
    if (value == _pull) return;
    if (attached) {
      _pull?.removeListener(markNeedsLayout);
      value?.addListener(markNeedsLayout);
    }
    _pull = value;
    markNeedsLayout();
  }

  double _inset;
  set inset(double value) {
    if (value == _inset) return;
    _inset = value;
    markNeedsLayout();
  }

  double Function(double width) _restInBody;
  set restInBody(double Function(double width) value) {
    if (value == _restInBody) return;
    _restInBody = value;
    markNeedsLayout();
  }

  TextDirection _direction;
  set direction(TextDirection value) {
    if (value == _direction) return;
    _direction = value;
    markNeedsLayout();
  }

  double _scrolled = 0;

  /// The light top: 0 not there, 1 whole.
  double _light = 0;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(markNeedsLayout);
    _pull?.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _position?.removeListener(markNeedsLayout);
    _pull?.removeListener(markNeedsLayout);
    super.detach();
  }

  static double _smooth(double way) {
    final t = clampDouble(way, 0, 1);
    return t * t * (3 - 2 * t);
  }

  void _put(RenderBox child, Offset at) =>
      (child.parentData! as BoxParentData).offset = at;

  @override
  void performLayout() {
    final wide = constraints.maxWidth;
    final page = BoxConstraints.tightFor(width: wide);
    final head = childForSlot(MenuSlot.head)!
      ..layout(page, parentUsesSize: true);
    final body = childForSlot(MenuSlot.body)!
      ..layout(page, parentUsesSize: true);
    _put(head, Offset.zero);
    _put(body, Offset(0, head.size.height));

    final position = _position;
    _scrolled = position != null && position.hasPixels
        ? math.max(0.0, position.pixels) + math.max(0.0, _pull?.pull ?? 0)
        : 0;
    final rest = head.size.height + _restInBody(wide);
    final stop = rest - MenuFixedSearch.fixedTop;
    final change = _smooth(1 - (stop - _scrolled) / MenuFixedSearch.changeWay);
    _light = clampDouble((_scrolled - stop + 26) / 30, 0, 1);

    final start = lerpDouble(
      RiderLook.side,
      MenuFixedSearch.fixedStart,
      change,
    )!;
    final ltr = _direction == TextDirection.ltr;
    final width = math.max(0.0, wide - start - RiderLook.side);
    final field = childForSlot(MenuSlot.field)!
      ..layout(
        BoxConstraints.tightFor(
          width: width,
          height: lerpDouble(
            MenuFixedSearch.restHeight,
            MenuFixedSearch.fixedHeight,
            change,
          ),
        ),
      );
    _put(
      field,
      Offset(
        ltr ? start : RiderLook.side,
        math.max(rest, _scrolled + MenuFixedSearch.fixedTop),
      ),
    );

    final back = childForSlot(MenuSlot.back)!
      ..layout(BoxConstraints.loose(Size(wide, 48)), parentUsesSize: true);
    // Its middle 26 under the phone's bar, then level with the field.
    const fixedMiddle =
        MenuFixedSearch.fixedTop + MenuFixedSearch.fixedHeight / 2;
    _put(
      back,
      Offset(
        ltr ? 1 : wide - 1 - back.size.width,
        _scrolled + lerpDouble(26, fixedMiddle, change)! - back.size.height / 2,
      ),
    );
    size = constraints.constrain(
      Size(wide, head.size.height + body.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final slot in MenuSlot.values) {
      if (slot == MenuSlot.field) _paintLight(context.canvas, offset);
      final child = childForSlot(slot)!;
      context.paintChild(
        child,
        offset + (child.parentData! as BoxParentData).offset,
      );
    }
  }

  /// The menu's blue where the phone's bar ends ([RiderBlueTop] covers the
  /// bar itself).
  Color get _blue {
    const sky = RiderSky.menuPage;
    return Color.lerp(
      sky.colors.first,
      sky.colors.last,
      clampDouble(_inset / (sky.height * sky.stops!.last), 0, 1),
    )!;
  }

  void _paintLight(Canvas canvas, Offset offset) {
    final top = offset.dy + _scrolled;
    final blue = _blue;
    // Before the light top: the name and the city fade out under the bar.
    final edge =
        clampDouble((_scrolled - 30) / 30, 0, 1) *
        (1 - _light) *
        (_inset > 0 ? 1 : 0);
    if (edge > 0) {
      final strip = Rect.fromLTWH(offset.dx, top, size.width, 8);
      canvas.drawRect(
        strip,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              blue.withValues(alpha: edge),
              blue.withValues(alpha: 0),
            ],
          ).createShader(strip),
      );
    }
    if (_light == 0) return;
    final box = Rect.fromLTRB(
      offset.dx,
      top - _inset,
      offset.dx + size.width,
      top + MenuFixedSearch.lightEnd,
    );
    // The soft shadow and the thin line stand under the edge only.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(box.left, box.bottom, box.width, 40));
    const shadow = BoxShadow(
      color: Color(0x141B1C20),
      blurRadius: 12,
      offset: Offset(0, 4),
    );
    canvas
      ..drawRect(
        box.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint()
          ..color = shadow.color.withValues(alpha: shadow.color.a * _light),
      )
      ..drawRect(
        Rect.fromLTWH(box.left, box.bottom, box.width, 1),
        Paint()..color = const Color(0xFFE3E6EE).withValues(alpha: _light),
      )
      ..restore();
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            blue.withValues(alpha: _light),
            Colors.white.withValues(alpha: _light),
          ],
          stops: [_inset / box.height, .92],
        ).createShader(box),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final slot in MenuSlot.values.reversed) {
      // What lies under the light top is not touched through it; a finger
      // there still scrolls the page.
      if (slot == MenuSlot.body &&
          _light >= .5 &&
          position.dy < _scrolled + MenuFixedSearch.lightEnd) {
        return true;
      }
      final child = childForSlot(slot)!;
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, at) => child.hitTest(result, position: at),
      );
      if (hit) return true;
    }
    return false;
  }

  bool _staysAtTop(RenderObject target) {
    final fixed = [childForSlot(MenuSlot.field), childForSlot(MenuSlot.back)];
    for (RenderObject? o = target; o != null && o != this; o = o.parent) {
      if (fixed.contains(o)) return true;
    }
    return false;
  }

  /// What is asked into view (a screen reader, the keyboard) comes to stand
  /// under the light top, never behind it.
  @override
  RevealedOffset getOffsetToReveal(
    RenderObject target,
    double alignment, {
    Rect? rect,
    Axis? axis,
  }) {
    final page = RenderAbstractViewport.of(
      parent,
    ).getOffsetToReveal(target, alignment, rect: rect, axis: axis);
    if (_staysAtTop(target)) {
      final now = _position?.pixels ?? 0;
      return RevealedOffset(
        offset: now,
        rect: page.rect.shift(Offset(0, page.offset - now)),
      );
    }
    final covered =
        (_inset + MenuFixedSearch.lightEnd) *
        (1 - clampDouble(alignment, 0, 1));
    return RevealedOffset(
      offset: page.offset - covered,
      rect: page.rect.shift(Offset(0, covered)),
    );
  }

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    final position = _position;
    if (descendant != null && position != null) {
      if (_staysAtTop(descendant)) return;
      // The menu fills the screen: nothing around it has to move too.
      RenderViewportBase.showInViewport(
        descendant: descendant,
        viewport: this,
        offset: position,
        rect: rect,
        duration: duration,
        curve: curve,
      );
      return;
    }
    super.showOnScreen(
      descendant: descendant,
      rect: rect,
      duration: duration,
      curve: curve,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}
