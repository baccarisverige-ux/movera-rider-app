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
class HomeSheetScroll extends StatefulWidget {
  const HomeSheetScroll({super.key, this.from = 0, required this.child});

  /// The drawn bar's gap above the screen bottom (owner, "New rider
  /// design"): 51 of 874, 17 over the home indicator's area. [w]:
  /// [ResSize.w].
  static double barGap(double inset, {double? w}) {
    final unit = (w ?? ResSize.w) * 375 / 402;
    return math.max(unit * 25, inset + unit * 17);
  }

  /// The drawn bar's height.
  static double barHeight({double? w}) => (w ?? ResSize.w) * 375 / 402 * 62;

  /// Apple's bar is a taller frame with its glass at the top: 21 pt below
  /// the glass are empty, so its full 13 pt are free on every phone.
  static double appleBarGap(double inset, {double? h}) {
    final unit = h ?? ResSize.h;
    return math.max(unit * 31, inset + unit * 8) - lower;
  }

  /// How much lower Apple's bar stands since 2026-12-26 (owner).
  static const double lower = 13;

  /// Owner 2026-12-07: a clear 12 pt between the bar's visible top and the
  /// sheet's last content, at every stop and for both bars.
  static const double barClear = 12;

  /// APPLEBAR 1.1, the one bar top in px up from the screen bottom: the
  /// system bar's measured glass top ([NativeGlassTabBar.barTop]), else
  /// today's Flutter bar's own visible top (owner: "Yes, same for all").
  static double barTopFromBottom(double inset) =>
      NativeGlassTabBar.barTop.value ?? barGap(inset) + barHeight();

  /// The soft fade at the bottom of the sheet's content.
  static const double fade = 16;

  /// Where the sheet's content ends, measured up from the screen bottom:
  /// [barClear] above the bar's visible top.
  static double contentEndFromBottom(double inset) =>
      barTopFromBottom(inset) + barClear;

  /// The page's own end at full: this much white under its last card, so it
  /// can be scrolled clear of the glass bar.
  static double pageEnd(double inset) =>
      barTopFromBottom(inset) + ResSize.w * 375 / 402 * 44;

  /// Where the page stands when it starts to scroll: a sheet pulled down a
  /// little and let go again keeps its place in the page.
  final double from;
  final Widget child;

  @override
  State<HomeSheetScroll> createState() => _HomeSheetScrollState();
}

class _HomeSheetScrollState extends State<HomeSheetScroll> {
  /// The sheet owns the scroll controller, so the start is given to the
  /// scroll view the way a list remembers its place.
  final PageStorageBucket _place = PageStorageBucket();
  bool _placed = false;

  @override
  Widget build(BuildContext context) {
    // Home's Scaffold has taken the phone's own inset out of [context].
    final view = View.of(context);
    final inset = view.padding.bottom / view.devicePixelRatio;
    return PullEndFloor(
      height: HomeSheetScroll.contentEndFromBottom(inset),
      child: PageStorage(
        bucket: _place,
        child: KeyedSubtree(
          key: const PageStorageKey('home-page'),
          child: Builder(
            builder: (context) {
              if (!_placed && widget.from > 0) {
                _place.writeState(context, widget.from);
              }
              _placed = true;
              return SingleChildScrollView(
                primary: true,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: HomeSheetScroll.pageEnd(inset),
                ),
                child: widget.child,
              );
            },
          ),
        ),
      ),
    );
  }
}
