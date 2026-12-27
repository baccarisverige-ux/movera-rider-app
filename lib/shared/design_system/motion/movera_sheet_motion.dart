import 'package:flutter/material.dart';
import 'package:movera_rider/shared/design_system/motion/movera_curves.dart';
import 'package:movera_rider/shared/design_system/motion/movera_durations.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:smooth_sheets/smooth_sheets.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';

class MoveraSheetMotion {
  const MoveraSheetMotion({
    required this.forward,
    required this.reverse,
    required this.forwardCurve,
    required this.reverseCurve,
  });

  final Duration forward;
  final Duration reverse;
  final Curve forwardCurve;
  final Curve reverseCurve;

  static MoveraSheetMotion of(BuildContext context) {
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduced) {
      return const MoveraSheetMotion(
        forward: MoveraDurations.reduced,
        reverse: MoveraDurations.reduced,
        forwardCurve: Curves.linear,
        reverseCurve: Curves.linear,
      );
    }
    return const MoveraSheetMotion(
      forward: MoveraDurations.sheetOpen,
      reverse: MoveraDurations.sheetClose,
      forwardCurve: MoveraCurves.open,
      reverseCurve: MoveraCurves.close,
    );
  }

  // Owner 2026-11-24 (iPhone): a sheet stops at its top and bottom stops;
  // bouncing let the Home sheet be over-dragged 120 px past its top, which
  // pushed "Where to?" under the status bar and opened a band under the nav.
  static final SheetPhysics physics = MoveraSheetPhysics();

  /// The sheet moves first, then its list. What a drag up still has left
  /// when the sheet is fully open and the list at its end goes to the list
  /// (PullEnd, owner 2026-12-25).
  static const SheetScrollConfiguration scroll = SheetScrollConfiguration(
    delegateUnhandledOverscrollToChild: true,
  );

  static SheetDecoration decoration({
    Color color = Colors.white,
    double? radius,
  }) {
    return MaterialSheetDecoration(
      size: SheetSize.fit,
      color: color,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(radius ?? MoveraTokens.radiusSheet),
      ),
    );
  }

  /// Owner-approved Add card pop-up: a straight top edge, a thin #E9E9E9
  /// top line and a soft shadow above (0 -8 24, 18 % black).
  static SheetDecoration flatDecoration({
    Color color = Colors.white,
    // False: no line and no shadow, only the straight edge.
    bool raised = true,
  }) {
    return BoxSheetDecoration(
      size: SheetSize.fit,
      decoration: BoxDecoration(
        color: color,
        border: raised
            ? const Border(top: BorderSide(color: Color(0xFFE9E9E9)))
            : null,
        boxShadow: !raised
            ? null
            : const [
                BoxShadow(
                  color: Color(0x2E000000),
                  offset: Offset(0, -8),
                  blurRadius: 24,
                ),
              ],
      ),
    );
  }
}

class MoveraModalSheetRoute<T> extends ModalSheetRoute<T> {
  MoveraModalSheetRoute({
    required super.builder,
    required this.closeDuration,
    super.barrierDismissible,
    super.swipeDismissible,
    super.swipeDismissSensitivity,
    super.barrierColor,
    super.barrierLabel,
    super.settings,
    required Duration openDuration,
    required Curve openCurve,
  }) : super(
         transitionDuration: openDuration,
         transitionCurve: openCurve,
         viewportBuilder: (context, child) => SheetViewport(child: child),
       );

  final Duration closeDuration;

  @override
  Duration get reverseTransitionDuration => closeDuration;
}
