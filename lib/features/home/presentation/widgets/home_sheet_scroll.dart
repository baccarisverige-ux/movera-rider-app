import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// UI-2: the expanded Home sheet holds more than a short phone (or large
/// text) can show. Its content scrolls inside the sheet instead of being cut
/// off under the bottom navigation; where everything fits there is nothing to
/// scroll, so the reference layout is unchanged.
///
/// It uses the sheet's [PrimaryScrollController], so a drag first moves the
/// sheet to the top stop, then scrolls, and a drag down at the top of the
/// content moves the sheet down again.
class HomeSheetScroll extends StatelessWidget {
  const HomeSheetScroll({super.key, required this.child});

  /// The floating pill's gap above the screen bottom (owner 2026-12-03:
  /// the same place at every sheet position). Owner 2026-12-26: [lower] than
  /// before, never into the home indicator's area. [h]: [ResSize.h].
  static double barGap(double inset, {double? h}) =>
      math.max(appleBarGap(inset, h: h), inset);

  /// Apple's bar is a taller frame with its glass at the top: 21 pt below
  /// the glass are empty, so its full 13 pt are free on every phone.
  static double appleBarGap(double inset, {double? h}) {
    final unit = h ?? ResSize.h;
    return math.max(unit * 31, inset + unit * 8) - lower;
  }

  /// How much lower the bar stands since 2026-12-26 (owner).
  static const double lower = 13;

  /// How much higher than on main the sheet's content end sits on this
  /// phone (main: 31 pt gap, the 52.08 pill, 2 pt clear).
  static double barRise(double inset) =>
      contentEndFromBottom(inset) - ResSize.h * (31 + 52.08 + 2);

  /// Today's bar is laid out 62 pt high and drawn at 84 %, 7 % bigger since
  /// 2026-12-26 (owner). Apple's bar keeps its own size.
  static const double barScale = 0.84 * 1.07;

  /// The pill's visible height.
  static const double barVisible = 62 * barScale;

  /// Owner 2026-12-07: a clear 12 pt between the bar's visible top and the
  /// sheet's last content, at every stop and for both bars.
  static const double barClear = 12;

  /// APPLEBAR 1.1, the one bar top in px up from the screen bottom: the
  /// system bar's measured glass top ([NativeGlassTabBar.barTop]), else
  /// today's Flutter bar's own visible top (owner: "Yes, same for all").
  static double barTopFromBottom(double inset) =>
      NativeGlassTabBar.barTop.value ?? barGap(inset) + ResSize.h * barVisible;

  /// The soft fade at the bottom of the sheet's content.
  static const double fade = 16;

  /// Where the sheet's content ends, measured up from the screen bottom:
  /// [barClear] above the bar's visible top.
  static double contentEndFromBottom(double inset) =>
      barTopFromBottom(inset) + barClear;

  static double navClearance(double inset) =>
      contentEndFromBottom(inset) + ResSize.h * fade - inset;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    // Home's Scaffold has taken the phone's own inset out of [context].
    final view = View.of(context);
    return PullEndFloor(
      height: contentEndFromBottom(view.padding.bottom / view.devicePixelRatio),
      child: SingleChildScrollView(
        primary: true,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.only(bottom: navClearance(inset)),
        child: child,
      ),
    );
  }
}
