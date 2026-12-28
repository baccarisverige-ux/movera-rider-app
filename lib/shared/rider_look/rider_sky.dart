import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'rider_look_colors.dart';

/// The light blue at the top of a page. It is painted in full down to [full]
/// points from the top of whatever box it fills, and is white at [height],
/// however tall that box is.
///
/// Owner 2026-12-24, "THE BLUE, FINAL RULE": every page is white, the blue
/// stands only behind the phone's own bar and a little below it. The colours
/// stand in [RiderLook], the heights here, and nowhere else.
@immutable
class RiderSky extends LinearGradient {
  /// Blue at the top edge, white at [height]. A page uses [RiderSky.top].
  const RiderSky(this.height, {this.above = 0, this.full = 0})
    : super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.sky, Colors.white],
      );

  const RiderSky._(
    this.height, {
    required this.above,
    required this.full,
    required super.colors,
    super.stops,
  }) : super(begin: Alignment.topCenter, end: Alignment.bottomCenter);

  /// THE rule for every page: [inset] is the height of the phone's own bar
  /// (59 on an iPhone with the island: full to 50, white at 115).
  const RiderSky.top(double inset)
    : this(inset + _below, full: inset > _short ? inset - _short : 0);

  /// As [RiderSky.top], with the very light [RiderLook.lightSky] in place
  /// of the blue (the Saved Places page, T15).
  const RiderSky.lightTop(double inset)
    : this._(
        inset + _below,
        above: 0,
        full: inset > _short ? inset - _short : 0,
        colors: const [RiderLook.lightSky, Colors.white],
      );

  /// A fixed top that the page slides under: the same blue, white at its
  /// lower edge ([height]).
  const RiderSky.fixed(this.height)
    : above = 0,
      full = height > _fixedFade ? height - _fixedFade : 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.sky, RiderLook.fixedSkyEnd],
      );

  /// White all over.
  const RiderSky.white(this.height)
    : above = 0,
      full = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.sheetGround, RiderLook.sheetGround],
      );

  /// The top of a sheet (owner 2026-12-24): the lightest blue at the edge,
  /// the page's blue at 30, white at 140 points from the sheet's top.
  const RiderSky.sheetTop()
    : height = 140,
      above = 0,
      full = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          RiderLook.sheetTopSky,
          RiderLook.sky,
          RiderLook.sheetGround,
        ],
        stops: const [0, 30 / 140, 1],
      );

  /// The top of rider Home's sheet, and only that one: as [RiderSky.sheetTop],
  /// plain white since the clean page (owner 2026-12-27).
  const RiderSky.homeSheetTop()
    : height = 140,
      above = 0,
      full = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          RiderLook.homeSheetTopSky,
          RiderLook.homeSheetSky,
          RiderLook.sheetGround,
        ],
        stops: const [0, 30 / 140, 1],
      );

  /// The menu page: its blue is there already at 70 % of the height.
  const RiderSky.menu(this.height)
    : above = 0,
      full = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.menuSky, RiderLook.menuSkyEnd],
        stops: const [0, .7],
      );

  /// White this far under the phone's bar; full to this far above its end.
  static const _below = 56.0;
  static const _short = 9.0;

  /// A fixed top is 60 points higher than the phone's bar.
  static const _fixedFade = 60 + _short;

  final double height;

  /// How far down the blue is painted in full, before it fades.
  final double full;

  /// How much of the blue lies above the box this fills (a sheet whose first
  /// strip is another box).
  final double above;

  /// A page on a phone with a bar of 59. [RiderBlueTop] takes the phone's
  /// own height in its place.
  static const page = RiderSky.top(59);

  /// THE ground of every bottom sheet. To make them all white again, put
  /// `RiderSky.white(140)` here; it stands nowhere else.
  static const sheet = RiderSky.sheetTop();
  static const menuPage = RiderSky.menu(850 / 3);

  /// The same colours in a box that starts [above] points further down.
  RiderSky shifted(double above) => RiderSky._(
    height,
    above: above,
    full: full,
    colors: colors,
    stops: stops,
  );

  bool get isMenu => colors.first == RiderLook.menuSky;

  /// [RiderSky.white]: the page has no blue at its top.
  bool get isWhite => colors.every((c) => c == RiderLook.sheetGround);

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final box = Rect.fromLTWH(
      rect.left,
      rect.top - above + full,
      rect.width,
      height - full,
    );
    return super.createShader(box, textDirection: textDirection);
  }

  @override
  bool operator ==(Object other) =>
      other is RiderSky &&
      other.height == height &&
      other.full == full &&
      other.above == above &&
      super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, height, full, above);
}

/// The blue top of a page, behind the clock and the battery up to the very
/// edge (owner, 2026-12-24: "make sure the top side is blue like this").
///
/// Use it around the whole body of a page, with no `SafeArea(top: true)`,
/// app bar or colour of its own above it; [child] keeps its content below
/// `MediaQuery.paddingOf(context).top` itself (a SafeArea INSIDE is fine).
///
/// The blue stands still. [child] scrolls and bounces over it, so no white
/// ever shows above; and what is scrolled up goes away under the same blue
/// at the status bar, so the clock stays readable.
///
/// How high the blue is follows from the phone's bar alone ([RiderSky.top]);
/// of [sky] only the menu page's own blue is kept.
class RiderBlueTop extends StatelessWidget {
  const RiderBlueTop({
    super.key,
    required this.child,
    this.sky = RiderSky.page,
    this.coverStatusBar = true,
  });

  final Widget child;
  final RiderSky sky;

  /// False on a page whose content never scrolls under the status bar.
  final bool coverStatusBar;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    final own = this.sky.isMenu || this.sky.isWhite;
    final sky = own ? this.sky : RiderSky.top(inset);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Dark clock and icons; Android draws no bar of its own on it.
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: sky),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            if (coverStatusBar && inset > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: inset,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('rider-blue-top-cover'),
                    decoration: BoxDecoration(gradient: sky),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The ground of the lower part of a sheet that is made of two boxes: [above]
/// points of the same sheet lie above the box this fills.
BoxDecoration riderSheetTopGround({double above = 0}) => BoxDecoration(
  gradient: above == 0 ? RiderSky.sheet : RiderSky.sheet.shifted(above),
);

/// The ground of every bottom sheet: round top corners, the very light blue
/// at the top ([RiderSky.sheet]). Pop-ups and small dialogs are white.
BoxDecoration riderSheetGround({
  RiderSky sky = RiderSky.sheet,
  double radius = RiderLook.sheetRadius,
  List<BoxShadow>? shadow,
}) => BoxDecoration(
  gradient: sky,
  borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
  boxShadow: shadow,
);
