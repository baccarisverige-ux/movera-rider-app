part of 'home.dart';

/// Home's one tab bar (owner 2026-12-04, one still bar): on Home's root
/// Stack above the sheet and the tab layer, 31 pt above the screen bottom
/// and at least 8 pt above the home indicator ([HomeSheetScroll.barGap]);
/// laid out 62 pt tall (52 item + 2 x 5 hitSlop) and drawn at 84% from its
/// bottom edge. The same bar on Home, Payment and Account; it never moves.
extension _HomeTabBar on _HomeState {
  /// Unused since ACTIVITY-TAB, kept by Rule 21.
  ///
  /// Schedule from the bar. From Payment or Account the rider lands on Home
  /// once Schedule's page covers it (step 8); a flow that never covers Home
  /// leaves the tab as it was.
  // ignore: unused_element
  void _openScheduleFromBar() {
    _homeWhenCovered = _tab.value != HomeTabs.home;
    unawaited(
      _openSchedule().whenComplete(() {
        if (mounted) _homeWhenCovered = false;
      }),
    );
  }

  Widget _tabBar(BuildContext context) {
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final inset = MediaQuery.paddingOf(context).bottom;
    // Step 9: the bar steps aside for the keyboard (Home's Scaffold does not
    // resize, and the iOS keyboard is translucent): faded out, no taps, out
    // of semantics, never moved.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reduced = MoveraMotion.reduced(context);
    final key = (
      viewportHeight,
      inset,
      ResSize.w,
      ResSize.h,
      NativeGlassTabBar.forceFallback,
      Localizations.localeOf(context),
      MediaQuery.textScalerOf(context),
      keyboard,
      reduced,
      NativeGlassTabBar.barFrameHeight,
    );
    if (_tabBarCache != null && _tabBarCacheKey == key) return _tabBarCache!;
    _tabBarCacheKey = key;
    final entries = <LiquidGlassNavEntry>[
      // Owner 2026-12-26: Home and Payment are a thin black line, filled blue
      // when chosen. Owner 2026-12-27: Activity (a clock with a small
      // arrow) and Account are a thin black line too; chosen, Account is filled blue and the clock as before. On
      // both bars; the chosen ones in their own colours (UIKit gets them as .alwaysOriginal).
      LiquidGlassNavEntry(
        iconAsset: AppAssets.tabHomeOutline,
        selectedIconAsset: AppAssets.tabHomeFilled,
        selectedIconInColor: true,
        label: context.l10n.navHome,
        onTap: () => _selectTab(HomeTabs.home),
      ),
      LiquidGlassNavEntry(
        iconAsset: AppAssets.navCardOutline,
        selectedIconAsset: AppAssets.navCardFilled,
        selectedIconInColor: true,
        label: context.l10n.navPayment,
        onTap: () => _selectTab(HomeTabs.payment),
      ),
      // ACTIVITY-TAB (owner 2026-12-08): was Schedule; scheduling stays on
      // Home (Later, Schedule card).
      LiquidGlassNavEntry(
        iconAsset: AppAssets.tabClockArrowLine,
        tintIcon: false,
        selectedIconAsset: AppAssets.tabClockSelected,
        selectedIconInColor: true,
        label: context.l10n.navActivityTab,
        onTap: () => _selectTab(HomeTabs.activity),
      ),
      LiquidGlassNavEntry(
        iconAsset: AppAssets.tabPersonLine,
        tintIcon: false,
        selectedIconAsset: AppAssets.tabPersonFilled,
        selectedIconInColor: true,
        label: context.l10n.navAccount,
        onTap: () => _selectTab(HomeTabs.account),
      ),
    ];
    // LENS-BAR (owner approved mockup 2026-12-13): today's bar on older
    // iOS, Android, web, as the system bar's backup, and on iOS 26 with
    // MOVERA_FORCE_FALLBACK_TABBAR=true (test build). A floating capsule
    // with a grey bubble at rest and a glass lens on touch.
    // Its own layer so the lens repaints without the sheet. The previous
    // bar (FrostedTabBarSurface + LiquidGlassNavRow) is kept unused, Rule 21.
    // Drawn at [HomeSheetScroll.barScale] from its bottom edge in the
    // 62-unit slot (the sheet's stops and the white below are measured
    // against it).
    final Widget todayBar = Transform.scale(
      scale: HomeSheetScroll.barScale,
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        height: ResSize.h * 62,
        child: RepaintBoundary(
          child: ValueListenableBuilder<int>(
            valueListenable: _tab,
            builder: (context, tab, _) => LensTabBar(
              surfaceKey: const ValueKey('home-tab-bar-surface'),
              selectedIndex: tab,
              selectedInk: NativeGlassTabBar.tabBlue,
              unselectedInk: NativeGlassTabBar.tabBlack,
              entries: entries,
            ),
          ),
        ),
      ),
    );
    // APPLEBAR 1.2 (dead strip, measured on the simulator: UIKit's bar is
    // 83 pt tall and bottom-pinned in the view, so its glass reached up to
    // 30.5 pt (375x667) / 16.3 pt (402x874) above the 62-unit slot, where
    // touches fell to Flutter). The slot grows upward only by that much
    // when the system bar can show; the bar, its frame and its look stay
    // where they are (bottom-pinned), and today's bar keeps its exact rect
    // (padded down by the same amount).
    final grow = NativeGlassTabBar.inUse
        ? math.max(0.0, NativeGlassTabBar.barFrameHeight - ResSize.h * 62)
        : 0.0;
    // Apple's slot may stand a little lower than today's bar may: today's
    // bar is lifted by the difference, so it never moves between the two.
    final gap = NativeGlassTabBar.inUse
        ? HomeSheetScroll.appleBarGap(inset)
        : HomeSheetScroll.barGap(inset);
    final lift = HomeSheetScroll.barGap(inset) - gap;
    final Widget slotTodayBar = Padding(
      padding: EdgeInsets.only(top: math.max(0, grow - lift), bottom: lift),
      child: todayBar,
    );
    return _tabBarCache = Positioned(
      left: ResSize.w * 30,
      right: ResSize.w * 30,
      top: viewportHeight - gap - ResSize.h * 62 - grow,
      child: AnimatedOpacity(
        opacity: keyboard ? 0 : 1,
        duration: reduced ? Duration.zero : HomeTabLayer.fade,
        child: IgnorePointer(
          ignoring: keyboard,
          child: ExcludeSemantics(
            excluding: keyboard,
            child: ValueListenableBuilder<int>(
              valueListenable: _tab,
              // On Home a vertical drag from the bar still moves the sheet below
              // (condition L): the bar lets the sheet be hit-tested too, and the
              // gesture arena gives taps and horizontal slides to the bar.
              // Outside the interceptor: on the iPhone and the web that one
              // takes every touch itself, and the sheet got none.
              builder: (context, tab, child) => _PassThroughBox(
                passThrough: tab == HomeTabs.home,
                child: child,
              ),
              child: PointerInterceptor(
                child: AdaptiveGlassTabBar(
                  // Owner 2026-12-07 (prototype): iOS 26+ shows Apple's
                  // system Liquid Glass bar; older iOS keeps this bar.
                  native: (context) => SizedBox(
                    height: ResSize.h * 62 + grow,
                    child: GlassBarGround(
                      origin: Offset(
                        ResSize.w * 30,
                        viewportHeight - gap - ResSize.h * 62 - grow,
                      ),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _tab,
                        builder: (context, tab, _) => NativeGlassTabBar(
                          key: const ValueKey('home-tab-bar-surface'),
                          selectedIndex: tab,
                          entries: entries,
                          // Owner 2026-12-08: no C5 v2 pictures (the glass
                          // paints them as one-colour blobs); today's SVG
                          // icons as on 4be92469 (nativeIcons kept unused,
                          // Rule 21).
                          // APPLEBAR safety: today's bar while the system bar
                          // is made, and for the session if it fails.
                          fallback: slotTodayBar,
                        ),
                      ),
                    ),
                  ),
                  fallback: slotTodayBar,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hit-tests its child as usual and then, while [passThrough] is true,
/// reports a miss so the widgets below (the sheet) are hit-tested too.
class _PassThroughBox extends SingleChildRenderObjectWidget {
  const _PassThroughBox({required this.passThrough, super.child});

  final bool passThrough;

  @override
  _RenderPassThroughBox createRenderObject(BuildContext context) =>
      _RenderPassThroughBox(passThrough);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPassThroughBox renderObject,
  ) {
    renderObject.passThrough = passThrough;
  }
}

class _RenderPassThroughBox extends RenderProxyBox {
  _RenderPassThroughBox(this.passThrough);

  bool passThrough;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final hit = super.hitTest(result, position: position);
    return passThrough ? false : hit;
  }
}

/// APPLEBAR 1.4: the white below the bar's top line. It takes every touch
/// (opaque) except inside the bar's slot ([side] from each edge, down to
/// [barBottom] above the screen bottom), where the bar already passes its
/// drags to the sheet (condition L).
class _WhiteBelowBar extends SingleChildRenderObjectWidget {
  const _WhiteBelowBar({
    super.key,
    required this.side,
    required this.barBottom,
    this.glass,
    super.child,
  });

  final double side;
  final double barBottom;

  /// Fable fix 5: the measured glass rect in this box's own coordinates;
  /// when set, the touch hole is no wider than it.
  final Rect? glass;

  @override
  _RenderWhiteBelowBar createRenderObject(BuildContext context) =>
      _RenderWhiteBelowBar(side, barBottom, glass);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWhiteBelowBar renderObject,
  ) {
    renderObject
      ..side = side
      ..barBottom = barBottom
      ..glass = glass;
  }
}

class _RenderWhiteBelowBar extends RenderProxyBox {
  _RenderWhiteBelowBar(this.side, this.barBottom, this.glass);

  double side;
  double barBottom;
  Rect? glass;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final g = glass;
    final inBar = g != null
        ? g.contains(position)
        : position.dx >= side &&
              position.dx <= size.width - side &&
              position.dy <= size.height - barBottom;
    if (inBar) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
