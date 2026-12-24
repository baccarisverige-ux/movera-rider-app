import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'rider_look_colors.dart';

/// The blue that fades out over [height] points from the top of whatever box
/// it fills, however tall that box is; below it is the last colour.
@immutable
class RiderSky extends LinearGradient {
  /// A page or a sheet: blue to white.
  const RiderSky(this.height, {this.above = 0})
    : super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.sky, Colors.white],
      );

  /// A fixed top that the page slides under.
  const RiderSky.fixed(this.height)
    : above = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.sky, RiderLook.fixedSkyEnd],
      );

  /// The menu page: its blue is there already at 70 % of the height.
  const RiderSky.menu(this.height)
    : above = 0,
      super(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [RiderLook.menuSky, RiderLook.menuSkyEnd],
        stops: const [0, .7],
      );

  final double height;

  /// How much of the blue lies above the box this fills (a sheet whose first
  /// strip is another box).
  final double above;

  /// The heights of the approved pictures.
  static const page = RiderSky(500 / 3);
  static const sheet = RiderSky(153);
  static const menuPage = RiderSky.menu(850 / 3);

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) =>
      super.createShader(
        Rect.fromLTWH(rect.left, rect.top - above, rect.width, height),
        textDirection: textDirection,
      );

  @override
  bool operator ==(Object other) =>
      other is RiderSky &&
      other.height == height &&
      other.above == above &&
      super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, height, above);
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

/// The ground of a sheet: round top corners and the blue fading to white.
BoxDecoration riderSheetGround({
  RiderSky sky = RiderSky.sheet,
  double radius = RiderLook.sheetRadius,
  List<BoxShadow>? shadow,
}) => BoxDecoration(
  gradient: sky,
  borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
  boxShadow: shadow,
);
