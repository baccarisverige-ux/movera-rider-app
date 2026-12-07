part of 'home.dart';

/// Home's one tab bar (owner 2026-12-04, one still bar): on Home's root
/// Stack above the sheet and the tab layer, 31 pt above the screen bottom
/// and at least 8 pt above the home indicator ([HomeSheetScroll.barGap]);
/// laid out 62 pt tall (52 item + 2 x 5 hitSlop) and drawn at 84% from its
/// bottom edge. The same bar on Home, Payment and Account; it never moves.
extension _HomeTabBar on _HomeState {
  /// Schedule from the bar. From Payment or Account the rider lands on Home
  /// once Schedule's page covers it (step 8); a flow that never covers Home
  /// leaves the tab as it was.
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
      Localizations.localeOf(context),
      MediaQuery.textScalerOf(context),
      keyboard,
      reduced,
      HomeSheetScroll.reportedBarHeight.value,
      HomeSheetScroll.reportedBarBottomInset.value,
    );
    if (_tabBarCache != null && _tabBarCacheKey == key) return _tabBarCache!;
    _tabBarCacheKey = key;
    final entries = <LiquidGlassNavEntry>[
      LiquidGlassNavEntry(
        iconAsset: AppAssets.solarHome,
        label: context.l10n.navHome,
        onTap: () => _selectTab(HomeTabs.home),
      ),
      LiquidGlassNavEntry(
        iconAsset: AppAssets.solarWallet,
        label: context.l10n.navPayment,
        onTap: () => _selectTab(HomeTabs.payment),
      ),
      LiquidGlassNavEntry(
        iconAsset: AppAssets.solarCalendar,
        label: context.l10n.navScheduleTab,
        onTap: _openScheduleFromBar,
        selects: false,
        canOpen: _scheduleCanOpen,
      ),
      LiquidGlassNavEntry(
        iconAsset: AppAssets.navAccountBlue,
        tintIcon: false,
        label: context.l10n.navAccount,
        onTap: () => _selectTab(HomeTabs.account),
      ),
    ];
    // Today's bar: older iOS, Android, web, and the fallback of the
    // system bar (APPLEBAR Fable point 1).
    final Widget todayBar = Transform.scale(
      scale: 0.84,
      alignment: Alignment.bottomCenter,
      // Owner 2026-12-03: a frosted, slightly transparent 3D
      // pill at every sheet position. Its own layer so the blur
      // and the lens repaint without the sheet.
      child: RepaintBoundary(
        child: FrostedTabBarSurface(
          key: const ValueKey('home-tab-bar-surface'),
          radius: 32,
          // UI-4: the vertical padding is passed to the items as
          // hitSlop, so the targets reach the bar's edges.
          padding: EdgeInsets.symmetric(horizontal: ResSize.w * 4),
          child: ValueListenableBuilder<int>(
            valueListenable: _tab,
            builder: (context, tab, _) => LiquidGlassNavRow(
              selectedIndex: tab,
              floatingFraction: 1,
              hitSlop: ResSize.h * 5,
              itemHeight: ResSize.h * 52,
              entries: entries,
            ),
          ),
        ),
      ),
    );
    return _tabBarCache = Positioned(
      left: ResSize.w * 30,
      right: ResSize.w * 30,
      // The bottom line (APPLEBAR): the same as top = viewport - gap - 62
      // for today's bar; the system bar's slot grows upward to its height.
      // The visible glass on the old line: Apple's frame hangs lower by
      // its empty part, but never off the screen (then the glass sits
      // higher; logged).
      bottom: HomeSheetScroll.barFrameBottom(inset),
      child: AnimatedOpacity(
        opacity: keyboard ? 0 : 1,
        duration: reduced ? Duration.zero : HomeTabLayer.fade,
        child: IgnorePointer(
          ignoring: keyboard,
          child: ExcludeSemantics(
            excluding: keyboard,
            child: PointerInterceptor(
              child: ValueListenableBuilder<int>(
                valueListenable: _tab,
                // On Home a vertical drag from the bar still moves the sheet below
                // (condition L): the bar lets the sheet be hit-tested too, and the
                // gesture arena gives taps and horizontal slides to the bar.
                builder: (context, tab, child) => _PassThroughBox(
                  passThrough: tab == HomeTabs.home,
                  child: child,
                ),
                child: AdaptiveGlassTabBar(
                  // Owner 2026-12-07 (prototype): iOS 26+ shows Apple's
                  // system Liquid Glass bar; older iOS keeps this bar.
                  native: (context) => SizedBox(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _tab,
                      builder: (context, tab, _) => NativeGlassTabBar(
                        selectedIndex: tab,
                        entries: entries,
                        fallback: todayBar,
                        fallbackHeight: ResSize.h * 62,
                        // One bar-height source: the sheet stops and the
                        // tab pages' bottom room follow Apple's bar.
                        onMeasured: (h, under) {
                          HomeSheetScroll.reportedBarHeight.value = h;
                          HomeSheetScroll.reportedBarBottomInset.value = under;
                          // ignore: invalid_use_of_protected_member
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
                  ),
                  fallback: todayBar,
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
