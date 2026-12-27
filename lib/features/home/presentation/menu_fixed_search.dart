import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, clampDouble;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

enum MenuSlot { head, back, body, field }

/// The menu's page inside its scroll view (owner, APPROVED-menu-page-2.png
/// and APPROVED-menu-scroll-animation.mp4): the banner ([head]) at the top
/// and the white sheet with round top corners and a small handle over it,
/// Where to ([field]) on the sheet. On scroll the sheet slides over the
/// banner, which goes up at half the speed and fades to white; the corners
/// and the handle melt away; Where to stops under the phone's bar and stays,
/// and the list goes under a white top with a soft shadow. All of it follows
/// the scroll itself, nothing runs on a clock.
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

  /// The banner, down under the sheet's corners, and [stretch] more.
  final Widget head;

  /// The back arrow on the banner.
  final Widget back;

  /// The sheet's cards and rows, with an empty room where [field] rests.
  final Widget body;
  final Widget field;

  /// The phone's own bar over the page.
  final double inset;

  /// A pull down at the top: the banner stretches by this much and the
  /// sheet follows. The scroll position never moves for it.
  final ValueListenable<double> stretch;

  /// Where to, at rest and fixed: always as high.
  static const double fieldHeight = 176 / 3;

  /// Where to's sides and its room under the sheet's top (measured on the
  /// approved picture: 60 px at 3 px a point).
  static const double fieldSide = 20;
  static const double fieldDown = 20;

  /// Where to fixed: its top under the phone's bar, and the white top's
  /// lower edge under it (measured on the approved film).
  static const double fixedTop = 11;
  static const double coverBelow = 6;

  /// The sheet's corners and its handle (47, 80 x 11 and 16 px).
  static const double corner = 47 / 3;
  static const double handleWidth = 80 / 3;
  static const double handleHeight = 11 / 3;
  static const double handleDown = 16 / 3;
  static const Color handleColor = Color(0xFFDEE0E6);

  /// The scroll before Where to stops in which the corners and the handle
  /// melt away.
  static const double meltWay = 40;

  /// The most the banner stretches (the approved film: about 24 pt).
  static const double stretchMost = 24;

  /// The white top's lower edge, from the screen's top, once fixed.
  static double coverEnd(double inset) =>
      inset + fixedTop + fieldHeight + coverBelow;

  /// The scroll at which Where to stops under the phone's bar.
  static double pinScroll(double inset, double width) =>
      MenuBanner.sheetTop(inset, width) + fieldDown - inset - fixedTop;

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

/// The owner's banner (owner-banner-plan-your-evening.png): full width from
/// 32 pt above the phone's bar's end; above it its first line goes on to the
/// top edge. [onSchedule] is the button drawn in it.
class MenuBanner extends StatelessWidget {
  const MenuBanner({
    super.key,
    required this.inset,
    required this.scheduleLabel,
    required this.onSchedule,
  });

  static const String asset = 'assets/images/menu/menu_banner_plan_evening.jpg';

  /// The picture's own size in pixels, and its button in it.
  static const Size _pixels = Size(1206, 720);
  static const Rect _button = Rect.fromLTRB(72, 460, 350, 525);

  /// How far over the picture's lower end the sheet starts.
  static const double _under = 20;

  final double inset;
  final String scheduleLabel;
  final VoidCallback onSchedule;

  /// The top of the words "Plan your" in the picture (px).
  static const double _wordsTop = 211;

  /// On the approved 402 pt page the words start 15.3 pt under the back
  /// arrow's middle. On a narrower phone the picture comes down just enough
  /// to keep that, so the arrow never touches the words (boss 2026-12-27);
  /// from 402 pt up nothing moves.
  static double pictureTop(double inset, double width) => math.max(
    math.max(0, inset - 32),
    inset +
        23 +
        (27 + _wordsTop / 3 - (59 + 23)) -
        width * _wordsTop / _pixels.width,
  );

  static double pictureHeight(double width) =>
      width * _pixels.height / _pixels.width;

  /// The picture's lower end on the page, under the sheet's corners.
  static double pictureBottom(double inset, double width) =>
      pictureTop(inset, width) + pictureHeight(width);

  /// The sheet's top on the page.
  static double sheetTop(double inset, double width) =>
      pictureBottom(inset, width) - _under;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final top = pictureTop(inset, width);
      final height = pictureHeight(width);
      final natural = pictureBottom(inset, width);
      // Stretched: larger from its top middle.
      final scale = box.maxHeight.isFinite && natural > 0
          ? math.max(1.0, box.maxHeight / natural)
          : 1.0;
      final perPixel = width / _pixels.width;
      Widget picture({Key? key}) => Image.asset(
        asset,
        key: key,
        width: width,
        height: height,
        fit: BoxFit.fill,
        excludeFromSemantics: true,
      );
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: natural,
          maxHeight: natural,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topCenter,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                if (top > 0)
                  // The picture's first line, up to the top edge.
                  Positioned(
                    left: 0,
                    top: 0,
                    width: width,
                    height: top + 1,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: double.infinity,
                        child: Transform(
                          alignment: Alignment.topCenter,
                          transform: Matrix4.diagonal3Values(
                            1,
                            (top + 1) / perPixel,
                            1,
                          ),
                          child: picture(),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  top: top,
                  width: width,
                  height: height,
                  child: picture(key: const ValueKey('menu-banner-picture')),
                ),
                // The drawn button, its touch at least 44 pt high.
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: Offset(0, top) + _button.center * perPixel,
                    width: math.max(44, _button.width * perPixel),
                    height: math.max(44, _button.height * perPixel),
                  ),
                  child: Semantics(
                    button: true,
                    label: scheduleLabel,
                    onTap: onSchedule,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: const ValueKey('menu-banner-schedule'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onSchedule,
                    ),
                  ),
                ),
              ],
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
  double _sheetTop = 0;
  double _pin = 0;

  /// The banner faded to white: 0 not at all, 1 whole.
  double _fade = 0;

  /// The corners and the handle: 1 whole, 0 gone.
  double _melt = 1;

  /// Where to fixed under the phone's bar.
  bool _fixed = false;

  /// The shadow under the white top: 0 none, 1 whole.
  double _shadow = 0;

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
    _sheetTop = MenuBanner.sheetTop(_inset, wide);
    _pin = MenuFixedSearch.pinScroll(_inset, wide);
    _fade = _pin <= 0 ? 1 : _smooth(_scrolled / _pin);
    _melt = clampDouble((_pin - _scrolled) / MenuFixedSearch.meltWay, 0, 1);
    _fixed = _scrolled >= _pin;
    _shadow = clampDouble((_scrolled - _pin) / 20, 0, 1);

    // The banner, at half the speed of the page.
    final head = childForSlot(MenuSlot.head)!
      ..layout(
        BoxConstraints.tightFor(
          width: wide,
          height: MenuBanner.pictureBottom(_inset, wide) + stretch,
        ),
      );
    _put(head, Offset(0, _scrolled / 2));

    final back = childForSlot(MenuSlot.back)!
      ..layout(BoxConstraints.loose(Size(wide, 48)), parentUsesSize: true);
    final ltr = _direction == TextDirection.ltr;
    // Its middle 23 pt under the phone's bar (the approved picture).
    _put(
      back,
      Offset(
        ltr ? 1 : wide - 1 - back.size.width,
        _scrolled / 2 + _inset + 23 - back.size.height / 2,
      ),
    );

    final body = childForSlot(MenuSlot.body)!
      ..layout(BoxConstraints.tightFor(width: wide), parentUsesSize: true);
    _put(body, Offset(0, _sheetTop + stretch));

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
        math.max(
          _sheetTop + stretch + MenuFixedSearch.fieldDown,
          _scrolled + _inset + MenuFixedSearch.fixedTop,
        ),
      ),
    );
    size = constraints.constrain(Size(wide, _sheetTop + body.size.height));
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

    // The white sheet, its corners and its handle.
    final body = childForSlot(MenuSlot.body)!;
    final sheetAt = offset + _at(MenuSlot.body);
    final radius = Radius.circular(MenuFixedSearch.corner * _melt);
    context.canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(
          sheetAt.dx,
          sheetAt.dy,
          size.width,
          body.size.height + 4000,
        ),
        topLeft: radius,
        topRight: radius,
      ),
      Paint()..color = Colors.white,
    );
    if (_melt > 0) {
      final handle = Rect.fromCenter(
        center: Offset(
          sheetAt.dx + size.width / 2,
          sheetAt.dy +
              MenuFixedSearch.handleDown +
              MenuFixedSearch.handleHeight / 2,
        ),
        width: MenuFixedSearch.handleWidth,
        height: MenuFixedSearch.handleHeight,
      );
      context.canvas.drawRRect(
        RRect.fromRectAndRadius(
          handle,
          const Radius.circular(MenuFixedSearch.handleHeight / 2),
        ),
        Paint()
          ..color = MenuFixedSearch.handleColor.withValues(
            alpha: MenuFixedSearch.handleColor.a * _melt,
          ),
      );
    }
    context.paintChild(body, sheetAt);
    if (_fixed) _paintCover(context.canvas, offset);
    final field = childForSlot(MenuSlot.field)!;
    context.paintChild(field, offset + _at(MenuSlot.field));
  }

  /// The white top over the list once Where to is fixed, and its soft
  /// shadow once the list goes under it.
  void _paintCover(Canvas canvas, Offset offset) {
    final box = Rect.fromLTRB(
      offset.dx,
      offset.dy + _scrolled,
      offset.dx + size.width,
      offset.dy + _scrolled + MenuFixedSearch.coverEnd(_inset),
    );
    if (_shadow > 0) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(box.left, box.bottom, box.width, 40));
      const shadow = BoxShadow(
        color: Color(0x161B1C20),
        blurRadius: 10,
        offset: Offset(0, 2),
      );
      canvas
        ..drawRect(
          box.shift(shadow.offset),
          shadow.toPaint()
            ..color = shadow.color.withValues(alpha: shadow.color.a * _shadow),
        )
        ..restore();
    }
    canvas.drawRect(box, Paint()..color = Colors.white);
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
      // The banner and its arrow under the sheet are not touched through it.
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
