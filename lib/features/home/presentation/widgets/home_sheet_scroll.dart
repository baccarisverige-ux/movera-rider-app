import 'dart:math' as math;

import 'package:flutter/material.dart';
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
  /// the same place at every sheet position): 31 pt as on main, and at
  /// least 8 pt above the home indicator on phones with a bottom inset.
  static double barGap(double inset) =>
      math.max(ResSize.h * 31, inset + ResSize.h * 8);

  /// How much higher than on main the pill sits on this phone; the collapsed
  /// sheet grows by the same amount so the "Where to?" card stays clear.
  /// APPLEBAR (owner "Apple bar, own size"): plus how much taller Apple's
  /// bar is than today's, so the sheet sits above it.
  static double barRise(double inset) =>
      barGap(inset) - ResSize.h * 31 + ResSize.h * (barVisibleNow - barVisible);

  /// The pill's visible height (62 pt laid out, drawn at 84%).
  static const double barVisible = 62 * 0.84;

  /// The one bar-height source (APPLEBAR): Apple's measured bar height in
  /// pt while the system bar shows, else null (today's bar).
  static final ValueNotifier<double?> reportedBarHeight = ValueNotifier(null);

  /// The room Apple's bar keeps under its visible capsule (pt); the bar
  /// is moved down by it so the capsule sits on the old bottom line.
  static final ValueNotifier<double> reportedBarBottomInset = ValueNotifier(0);

  /// Where the tab bar's frame bottom sits above the screen bottom: the
  /// old bottom line, lowered by the empty room under Apple's glass, but
  /// never below the screen edge.
  static double barFrameBottom(double inset) {
    final want = barGap(inset) - reportedBarBottomInset.value;
    if (want < 0) {
      debugPrint(
        'APPLEBAR glass raised by ${-want} pt (frame would leave the screen)',
      );
      return 0;
    }
    return want;
  }

  /// The visible bar height now, in design units (times ResSize.h).
  static double get barVisibleNow {
    final r = reportedBarHeight.value;
    return r == null ? barVisible : r / ResSize.h;
  }

  /// The soft fade at the bottom of the sheet's content.
  static const double fade = 16;

  /// Where the sheet's content ends, measured up from the screen bottom:
  /// 2 pt above the pill's visible top.
  static double contentEndFromBottom(double inset) =>
      barGap(inset) + ResSize.h * (barVisibleNow + 2);

  static double navClearance(double inset) =>
      contentEndFromBottom(inset) + ResSize.h * fade - inset;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      primary: true,
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.only(
        bottom: navClearance(MediaQuery.paddingOf(context).bottom),
      ),
      child: child,
    );
  }
}
