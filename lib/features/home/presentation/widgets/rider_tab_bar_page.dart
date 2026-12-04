import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// Owner 2026-12-04: the floating glass tab bar stays on the tab pages too
/// (Payment, Schedule, Account), with [tab] selected, in the same place as on
/// Home. The page's content ends above the bar with a soft fade, so nothing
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

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final inset = media.padding.bottom;
    final keyboard = media.viewInsets.bottom > 0;
    final contentEnd = HomeSheetScroll.contentEndFromBottom(inset);
    final fade = ResSize.h * HomeSheetScroll.fade;
    final barTop =
        media.size.height - HomeSheetScroll.barGap(inset) - ResSize.h * 62;
    final l10n = context.l10n;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        children: [
          Positioned.fill(
            bottom: keyboard ? 0 : contentEnd,
            child: keyboard
                ? child
                : ShaderMask(
                    key: const ValueKey('rider-tab-page-fade'),
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [Colors.black, Colors.transparent],
                      stops: [
                        rect.height <= 0
                            ? 0
                            : (1 - fade / rect.height).clamp(0.0, 1.0),
                        1,
                      ],
                    ).createShader(rect),
                    // The page lays out as if the bar were its bottom edge.
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: true,
                      child: child,
                    ),
                  ),
          ),
          if (!keyboard)
            Positioned(
              left: ResSize.w * 30,
              right: ResSize.w * 30,
              top: barTop,
              child: Transform.scale(
                scale: 0.84,
                alignment: Alignment.bottomCenter,
                child: RepaintBoundary(
                  child: FrostedTabBarSurface(
                    key: const ValueKey('rider-tab-page-bar'),
                    radius: 32,
                    padding: EdgeInsets.symmetric(horizontal: ResSize.w * 4),
                    child: LiquidGlassNavRow(
                      selectedIndex: tab,
                      floatingFraction: 1,
                      hitSlop: ResSize.h * 5,
                      itemHeight: ResSize.h * 52,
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
