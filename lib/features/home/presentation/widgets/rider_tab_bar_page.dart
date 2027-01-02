import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// A tab page's frame (Payment, Account) in Home's tab layer: Home's one
/// tab bar floats above it (owner 2026-12-04, Fable step 5). The page's
/// content ends above the bar with a soft fade, so nothing is ever behind or
/// under it; while the keyboard is up the page uses the full height.
class RiderTabBarPage extends StatelessWidget {
  const RiderTabBarPage({super.key, required this.child});

  final Widget child;

  /// [ResSize.h], or 1 before ScreenUtil is set up (bare widget tests).
  static (double, double) _scale() {
    try {
      return (ResSize.w, ResSize.h);
    } on Error {
      return (1, 1);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double?>(
    // APPLEBAR 1.1: the one bar top; the page re-fits when it changes.
    valueListenable: NativeGlassTabBar.barTop,
    builder: (context, _, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final media = MediaQuery.of(context);
    final (w, h) = _scale();
    final inset = media.padding.bottom;
    final keyboard = media.viewInsets.bottom > 0;
    final contentEnd =
        (NativeGlassTabBar.barTop.value ??
            HomeSheetScroll.barGap(inset, w: w) +
                HomeSheetScroll.barHeight(w: w)) +
        HomeSheetScroll.barClear;
    final fade = h * HomeSheetScroll.fade;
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
                child: PullEndFloor(height: clear, child: child),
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
        ],
      ),
    );
  }
}
