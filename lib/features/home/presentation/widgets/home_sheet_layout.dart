import 'package:flutter/widgets.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// Owner round 1 ("make everything even"): one vertical gap between the
/// sections of the expanded Home sheet, one corner radius for its cards and
/// one side margin for its content. Design pixels go through [ResSize].
abstract final class HomeSheetLayout {
  /// The gap between two sections of the expanded sheet, in design px
  /// (home sheet v3e step 4: 9, was 14).
  static const double sectionGapDesign = 9;

  /// The corner radius of every card on the expanded sheet.
  static const double cardRadius = 20;

  /// The sheet content's side margin, in design px.
  static const double sideMarginDesign = 18;

  /// Home sheet v3e step 4 (owner "ALL must be on the screen"): the
  /// shrinkable parts of the full page, in design px. They take what the
  /// fixed parts leave, between these sizes.
  static const double pictureMaxDesign = 66;
  static const double pictureMinDesign = 58;
  static const double journeyMaxDesign = 80;
  static const double journeyMinDesign = 72;

  static double get sectionGap => ResSize.h * sectionGapDesign;

  static double get sideMargin => ResSize.w * sideMarginDesign;
}

/// Home sheet v3e step 4: the sizes the full page was fitted to, for the
/// plan-ahead picture and the journey cards. [shrink] runs from 0 (largest)
/// to 1 (smallest); without a [HomeSheetFit] above them they use 0.
class HomeSheetFit extends InheritedWidget {
  const HomeSheetFit({super.key, required this.shrink, required super.child});

  final double shrink;

  static double _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeSheetFit>()?.shrink ?? 0;

  static double _lerp(double max, double min, double t) =>
      ResSize.h * (max + (min - max) * t.clamp(0.0, 1.0));

  /// The plan-ahead picture's height, in px.
  static double pictureOf(BuildContext context) => _lerp(
    HomeSheetLayout.pictureMaxDesign,
    HomeSheetLayout.pictureMinDesign,
    _of(context),
  );

  /// A journey card's height, in px.
  static double journeyOf(BuildContext context) => _lerp(
    HomeSheetLayout.journeyMaxDesign,
    HomeSheetLayout.journeyMinDesign,
    _of(context),
  );

  /// How many px the shrinkable parts can give up in all.
  static double get room =>
      ResSize.h *
      (HomeSheetLayout.pictureMaxDesign -
          HomeSheetLayout.pictureMinDesign +
          HomeSheetLayout.journeyMaxDesign -
          HomeSheetLayout.journeyMinDesign);

  @override
  bool updateShouldNotify(HomeSheetFit oldWidget) => oldWidget.shrink != shrink;
}
