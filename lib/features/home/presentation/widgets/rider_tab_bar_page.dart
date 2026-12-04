import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// Owner 2026-12-04: the floating glass tab bar stays on the tab pages too
/// (Payment and Account; not Schedule, owner 2026-12-04), with [tab]
/// selected, in the same place as on Home. The page's content ends above the bar with a soft fade, so nothing
/// is ever behind or under it. A tab on the bar calls [onTab] with its index
/// (the page then closes and Home opens that tab). While the keyboard is up
/// the bar steps aside so it never covers a text field.
class RiderTabBarPage extends StatelessWidget {
  const RiderTabBarPage({
    super.key,
    required this.tab,
    required this.onTab,
    required this.child,
  });

  final int tab;
  final ValueChanged<int> onTab;
  final Widget child;

  static double _scaleW() {
    try {
      return ResSize.w;
    } on Error {
      return 1;
    }
  }

  /// [ResSize.h], or 1 before ScreenUtil is set up (bare widget tests).
  static double _scale() {
    try {
      return ResSize.h;
    } on Error {
      return 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final h = _scale();
    final inset = media.padding.bottom;
    final keyboard = media.viewInsets.bottom > 0;
    final barGap = inset + h * 8 > h * 31 ? inset + h * 8 : h * 31;
    final contentEnd = barGap + h * (HomeSheetScroll.barVisible + 2);
    final fade = h * HomeSheetScroll.fade;
    final barTop = media.size.height - barGap - h * 62;
    final l10n = context.l10n;
    // The page keeps its full height (so its own open/close slide is the
    // same as without the bar), is told the bar is its bottom edge, and is
    // faded out above the bar: nothing is drawn behind or under it.
    final clear = keyboard ? 0.0 : contentEnd;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        children: [
          Positioned.fill(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) {
                final end = rect.height <= 0
                    ? 1.0
                    : (1 - clear / rect.height).clamp(0.0, 1.0);
                final start = rect.height <= 0
                    ? 1.0
                    : (end - fade / rect.height).clamp(0.0, 1.0);
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [
                    Colors.black,
                    Colors.black,
                    Colors.transparent,
                    Colors.transparent,
                  ],
                  stops: keyboard ? const [0, 1, 1, 1] : [0, start, end, 1],
                ).createShader(rect);
              },
              child: MediaQuery(
                data: media.copyWith(
                  padding: media.padding.copyWith(
                    bottom: keyboard ? media.padding.bottom : contentEnd,
                  ),
                  viewPadding: media.viewPadding.copyWith(
                    bottom: keyboard ? media.viewPadding.bottom : contentEnd,
                  ),
                ),
                child: child,
              ),
            ),
          ),
          // Where the page's visible content ends (tests).
          Positioned(
            key: const ValueKey('rider-tab-page-content-end'),
            left: 0,
            right: 0,
            bottom: clear,
            height: 0,
            child: const SizedBox.shrink(),
          ),
          if (!keyboard)
            Positioned(
              left: 30 * _scaleW(),
              right: 30 * _scaleW(),
              top: barTop,
              child: Transform.scale(
                scale: 0.84,
                alignment: Alignment.bottomCenter,
                child: RepaintBoundary(
                  child: FrostedTabBarSurface(
                    key: const ValueKey('rider-tab-page-bar'),
                    radius: 32,
                    padding: EdgeInsets.symmetric(horizontal: 4 * _scaleW()),
                    child: LiquidGlassNavRow(
                      selectedIndex: tab,
                      floatingFraction: 1,
                      hitSlop: h * 5,
                      itemHeight: h * 52,
                      entries: [
                        for (final (i, icon, label) in [
                          (0, AppAssets.solarHome, l10n.navHome),
                          (1, AppAssets.solarWallet, l10n.navPayment),
                          (2, AppAssets.solarCalendar, l10n.navScheduleTab),
                          (3, AppAssets.solarUser, l10n.navAccount),
                        ])
                          LiquidGlassNavEntry(
                            iconAsset: icon,
                            label: label,
                            onTap: () {
                              if (i != tab) onTab(i);
                            },
                            // Schedule opens its own page, never selected.
                            selects: i != 2,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
