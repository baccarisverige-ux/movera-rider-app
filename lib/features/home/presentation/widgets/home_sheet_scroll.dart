import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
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
  /// APPLEBAR (owner: keep the first bar, adjust only the sheet): plus how
  /// much taller Apple's bar is than today's, so the sheet sits above it.
  static double barRise(double inset) =>
      barGap(inset) -
      ResSize.h * 31 +
      ResSize.h * (barRoomNow - (barVisible + 2));

  /// The pill's visible height (62 pt laid out, drawn at 84%).
  static const double barVisible = 62 * 0.84;

  /// Apple's iOS 26 UITabBar height in pt: its real UIKit frame (and
  /// intrinsic height), measured on the iOS 26 simulator on 402x874 and
  /// 375x667 alike (run 47927276445). The first bar (4be92469) pins it to
  /// the bottom of its 62 pt slot, so its top is this far above the old
  /// bottom line.
  static const double appleBarHeight = 83;

  /// The one bar height the sheet and the tab pages use, in design units
  /// (times ResSize.h): Apple's bar when it is shown, else today's pill.
  static double get barVisibleNow =>
      NativeGlassTabBar.supported ? appleBarHeight / ResSize.h : barVisible;

  /// Owner 2026-12-07: a clear 12 pt between Apple's bar top and the sheet's
  /// last content (Where to? when down, the last row at middle and full).
  static const double appleBarClear = 12;

  /// The one bar rule, in design units: the bar's height plus the clear
  /// space above it (Apple's bar: 83 + 12 pt; today's pill: 52.08 + 2).
  static double get barRoomNow => NativeGlassTabBar.supported
      ? (appleBarHeight + appleBarClear) / ResSize.h
      : barVisible + 2;

  /// The soft fade at the bottom of the sheet's content.
  static const double fade = 16;

  /// Where the sheet's content ends, measured up from the screen bottom:
  /// 2 pt above the pill's visible top.
  static double contentEndFromBottom(double inset) =>
      barGap(inset) + ResSize.h * barRoomNow;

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
