import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, clampDouble;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

enum MenuSlot { head, back, body, field }

/// The menu's page inside its scroll view (owner, "New rider design",
/// 04-menu.png and the film menu-scroll): the road ([head]) at the top, its
/// lower end white, and Where to ([field]) over it. On scroll the road goes
/// up at a little over half the speed and fades away; Where to stops under
/// the phone's bar and stays, and only then the line comes under it and the
/// list goes under the white top. All of it follows the scroll itself,
/// nothing runs on a clock.
class MenuFixedSearch
    extends SlottedMultiChildRenderObjectWidget<MenuSlot, RenderBox> {
  const MenuFixedSearch({
    super.key,
    required this.head,
    required this.back,
    required this.body,
    required this.field,
    required this.inset,
    required this.stretch,
  });

  /// The road, and [stretch] more.
  final Widget head;

  /// The back arrow on the road.
  final Widget back;

  /// The cards and rows, with an empty room where [field] rests.
  final Widget body;
  final Widget field;

  /// The phone's own bar over the page.
  final double inset;

  /// A pull down at the top: the road stretches by this much and the
  /// page follows. The scroll position never moves for it.
  final ValueListenable<double> stretch;

  /// Where to, at rest and fixed: always as high, and its sides.
  static const double fieldHeight = 61.5;
  static const double fieldSide = 16.17;

  /// Where to's top when it stays: 54 pt on the film's phone, whose bar is
  /// 59 high; on a phone with a low bar just under it.
  static double fixedTop(double inset) => inset >= 44 ? inset - 5 : inset + 4;

  /// The room under it, down to the line's lower edge.
  static const double coverBelow = 8.5;

  /// The most the road stretches.
  static const double stretchMost = 24;

  /// The film's way of Where to from rest to its place at the top; the
  /// numbers of the film are points of this way.
  static const double filmWay = 107.33;

  /// The white top's lower edge, from the screen's top, once fixed.
  static double coverEnd(double inset) =>
      fixedTop(inset) + fieldHeight + coverBelow;

  /// The scroll at which Where to stops under the phone's bar.
  static double pinScroll(double inset, double width) =>
      math.max(0, MenuBanner.fieldTop(width) - fixedTop(inset));

  @override
  Iterable<MenuSlot> get slots => MenuSlot.values;

  @override
  Widget childForSlot(MenuSlot slot) => switch (slot) {
    MenuSlot.head => head,
    MenuSlot.back => back,
    MenuSlot.body => body,
    MenuSlot.field => field,
  };

  @override
  RenderMenuFixedSearch createRenderObject(BuildContext context) =>
      RenderMenuFixedSearch(
        position: Scrollable.maybeOf(context)?.position,
        pull: PullEnd.lookOf(context),
        inset: inset,
        stretch: stretch,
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
    ..stretch = stretch
    ..direction = Directionality.of(context);
}

/// The owner's picture of the road (source/road.png): full width from the
/// screen's top, its lower end runs out into white.
class MenuBanner extends StatelessWidget {
  const MenuBanner({super.key});

  static const String asset = 'assets/images/menu/menu_road.webp';

  /// The picture's own size in pixels.
  static const Size _pixels = Size(1206, 690);

  static double pictureHeight(double width) =>
      width * _pixels.height / _pixels.width;

  /// Where to's top over the picture.
  static double fieldTop(double width) => width * 484 / _pixels.width;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final natural = pictureHeight(box.maxWidth);
      // Stretched: larger from its top middle.
      final scale = box.maxHeight.isFinite && natural > 0
          ? math.max(1.0, box.maxHeight / natural)
          : 1.0;
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: natural,
          maxHeight: natural,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topCenter,
            child: Image.asset(
              asset,
              key: const ValueKey('menu-banner-picture'),
              width: box.maxWidth,
              height: natural,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
        ),
      );
    },
  );
}

class RenderMenuFixedSearch extends RenderBox
    with SlottedContainerRenderObjectMixin<MenuSlot, RenderBox>
    implements RenderAbstractViewport {
  RenderMenuFixedSearch({
    required ScrollPosition? position,
    required PullEndLook? pull,
    required double inset,
    required ValueListenable<double> stretch,
    required TextDirection direction,
  }) : _position = position,
       _pull = pull,
       _inset = inset,
       _stretch = stretch,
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

  ValueListenable<double> _stretch;
  set stretch(ValueListenable<double> value) {
    if (value == _stretch) return;
    if (attached) {
      _stretch.removeListener(markNeedsLayout);
      value.addListener(markNeedsLayout);
    }
    _stretch = value;
    markNeedsLayout();
  }

  TextDirection _direction;
  set direction(TextDirection value) {
    if (value == _direction) return;
    _direction = value;
    markNeedsLayout();
  }

  double _scrolled = 0;

  /// The road faded to white: 0 not at all, 1 whole.
  double _fade = 0;

  /// Where to fixed under the phone's bar.
  bool _fixed = false;

  /// The white top and its line: 0 none, 1 whole.
  double _cover = 0;

  /// The white page's top, from Where to's.
  static const double _whiteDown = 69.3;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(markNeedsLayout);
    _pull?.addListener(markNeedsLayout);
    _stretch.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _position?.removeListener(markNeedsLayout);
    _pull?.removeListener(markNeedsLayout);
    _stretch.removeListener(markNeedsLayout);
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
    final position = _position;
    _scrolled = position != null && position.hasPixels
        ? math.max(0.0, position.pixels) + math.max(0.0, _pull?.pull ?? 0)
        : 0;
    final stretch = _scrolled > 0
        ? 0.0
        : clampDouble(_stretch.value, 0, MenuFixedSearch.stretchMost);
    final top = MenuBanner.fieldTop(wide);
    final pin = MenuFixedSearch.pinScroll(_inset, wide);
    _fixed = _scrolled >= pin;
    // The film: the road is gone at 105 of its way, the top is white and
    // has its line at 110.
    final film = pin <= 0
        ? MenuFixedSearch.filmWay + _scrolled
        : _scrolled / pin * MenuFixedSearch.filmWay;
    _fade = _smooth((film - 35) / 70);
    _cover = _smooth((film - 88) / 22);

    // The road, at a little over half the speed of the page.
    final head = childForSlot(MenuSlot.head)!
      ..layout(
        BoxConstraints.tightFor(
          width: wide,
          height: MenuBanner.pictureHeight(wide) + stretch,
        ),
      );
    _put(head, Offset(0, _scrolled * .45));

    final back = childForSlot(MenuSlot.back)!
      ..layout(BoxConstraints.loose(Size(wide, 48)), parentUsesSize: true);
    final ltr = _direction == TextDirection.ltr;
    // Its middle 23 pt under the phone's bar (the approved picture).
    _put(
      back,
      Offset(
        ltr ? 1 : wide - 1 - back.size.width,
        _scrolled * .45 + _inset + 23 - back.size.height / 2,
      ),
    );

    final body = childForSlot(MenuSlot.body)!
      ..layout(BoxConstraints.tightFor(width: wide), parentUsesSize: true);
    _put(body, Offset(0, top + stretch));

    final field = childForSlot(MenuSlot.field)!
      ..layout(
        BoxConstraints.tightFor(
          width: math.max(0.0, wide - 2 * MenuFixedSearch.fieldSide),
          height: MenuFixedSearch.fieldHeight,
        ),
      );
    _put(
      field,
      Offset(
        MenuFixedSearch.fieldSide,
        math.max(top + stretch, _scrolled + MenuFixedSearch.fixedTop(_inset)),
      ),
    );
    size = constraints.constrain(Size(wide, top + body.size.height));
  }

  Offset _at(MenuSlot slot) =>
      (childForSlot(slot)!.parentData! as BoxParentData).offset;

  @override
  void paint(PaintingContext context, Offset offset) {
    final head = childForSlot(MenuSlot.head)!;
    final headAt = offset + _at(MenuSlot.head);
    context.paintChild(head, headAt);
    if (_fade > 0) {
      context.canvas.drawRect(
        headAt & head.size,
        Paint()..color = Colors.white.withValues(alpha: _fade),
      );
    }
    final back = childForSlot(MenuSlot.back)!;
    final backAlpha = ((1 - _fade) * 255).round();
    if (backAlpha >= 255) {
      context.paintChild(back, offset + _at(MenuSlot.back));
    } else if (backAlpha > 0) {
      context.pushOpacity(
        offset,
        backAlpha,
        (context, at) => context.paintChild(back, at + _at(MenuSlot.back)),
      );
    }

    final body = childForSlot(MenuSlot.body)!;
    final bodyAt = offset + _at(MenuSlot.body);
    context.canvas.drawRect(
      Rect.fromLTWH(
        bodyAt.dx,
        bodyAt.dy + _whiteDown,
        size.width,
        body.size.height + 4000,
      ),
      Paint()..color = Colors.white,
    );
    final field = childForSlot(MenuSlot.field)!;
    final fieldAt = offset + _at(MenuSlot.field);
    // Under the cards: they stand on the same white.
    _paintFieldShadow(context.canvas, fieldAt & field.size, .11 * (1 - _cover));
    context.paintChild(body, bodyAt);
    if (_cover > 0) _paintCover(context.canvas, offset);
    _paintFieldShadow(context.canvas, fieldAt & field.size, .03 * _cover);
    context.paintChild(field, fieldAt);
  }

  /// Where to's shadow: on the road, almost gone on the white top.
  static void _paintFieldShadow(Canvas canvas, Rect field, double alpha) {
    if (alpha <= 0) return;
    final shadow = BoxShadow(
      color: const Color(0xFF323C5A).withValues(alpha: alpha),
      blurRadius: 16,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        field.left + 6.7,
        field.top + 10,
        field.right - 6.7,
        field.bottom + 5.3,
        const Radius.circular(20),
      ),
      shadow.toPaint(),
    );
  }

  /// The white top over the list and the line under it.
  void _paintCover(Canvas canvas, Offset offset) {
    final box = Rect.fromLTWH(
      offset.dx,
      offset.dy + _scrolled,
      size.width,
      MenuFixedSearch.coverEnd(_inset),
    );
    canvas
      ..drawRect(box, Paint()..color = Colors.white.withValues(alpha: _cover))
      ..drawRect(
        Rect.fromLTRB(box.left, box.bottom - 1, box.right, box.bottom),
        Paint()..color = HomeDesign.lineScrolled.withValues(alpha: _cover),
      );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final slot in MenuSlot.values.reversed) {
      // What lies under the white top is not touched through it; a finger
      // there still scrolls the page.
      if (slot == MenuSlot.body &&
          _fixed &&
          position.dy < _scrolled + MenuFixedSearch.coverEnd(_inset)) {
        return true;
      }
      // The road and its arrow under the page are not touched through it.
      if ((slot == MenuSlot.head || slot == MenuSlot.back) &&
          position.dy >= _at(MenuSlot.body).dy) {
        continue;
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
    final fixed = childForSlot(MenuSlot.field);
    for (RenderObject? o = target; o != null && o != this; o = o.parent) {
      if (o == fixed) return true;
    }
    return false;
  }

  /// What is asked into view (a screen reader, the keyboard) comes to stand
  /// under the white top, never behind it.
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
        MenuFixedSearch.coverEnd(_inset) * (1 - clampDouble(alignment, 0, 1));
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
