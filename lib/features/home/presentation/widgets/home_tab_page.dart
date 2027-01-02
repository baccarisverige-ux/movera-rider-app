import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/shared/widgets/horizontal_swipe.dart';

/// Bottom-bar order on Home: Home, Payment, Activity, Account.
abstract final class HomeTabs {
  static const int home = 0;
  static const int payment = 1;

  /// ACTIVITY-TAB (owner 2026-12-08): the Rides page as a tab.
  static const int activity = 2;

  /// Unused since ACTIVITY-TAB, kept by Rule 21 (was the Schedule tab).
  static const int schedule = 2;
  static const int account = 3;
  static const int last = account;

  /// The pages a horizontal swipe moves between, in the bar's order (owner
  /// 2026-12-08 "Yes, add Activity"): Home, Payment, Activity, Account.
  static const List<int> swipeOrder = [home, payment, activity, account];

  /// The tabs shown as pages in Home's tab layer.
  static const List<int> pages = [payment, activity, account];

  /// The tab a swipe left (forward) from [tab] opens, or null at the end.
  static int? nextOf(int tab) {
    final i = swipeOrder.indexOf(tab);
    return i < 0 || i + 1 >= swipeOrder.length ? null : swipeOrder[i + 1];
  }

  /// The tab a swipe right (back) from [tab] returns to.
  static int previousOf(int tab) {
    final i = swipeOrder.indexOf(tab);
    return i <= 0 ? home : swipeOrder[i - 1];
  }
}

/// Home's tab layer (owner 2026-12-04, one still bar; Fable step 5): the
/// Payment, Activity and Account pages over Home, under Home's one tab bar. No route
/// is pushed: [tab] says which page shows, [onSelect] changes it.
///
/// The layer is opaque (the scaffold colour) and fades in and out against
/// Home over [fade]; a page that takes another page's place comes the same
/// way ("New rider design": out of a soft blur). With reduce motion both
/// change at once. Each page is built on its first selection, kept
/// while the rider stays on the tabs, and disposed when Home shows again.
/// [onCovering] reports when the layer fully covers Home (Home then goes
/// offstage) and when it starts to leave.
class HomeTabLayer extends StatefulWidget {
  const HomeTabLayer({
    super.key,
    required this.tab,
    required this.onSelect,
    required this.pageFor,
    this.onCovering,
  });

  final ValueListenable<int> tab;
  final ValueChanged<int> onSelect;
  final Widget Function(int tab) pageFor;
  final ValueChanged<bool>? onCovering;

  static const Duration fade = Duration(milliseconds: 340);

  /// The blur a page comes out of, on the design's 402 wide screen.
  static const double blur = 5;

  @override
  State<HomeTabLayer> createState() => _HomeTabLayerState();
}

class _HomeTabLayerState extends State<HomeTabLayer>
    with TickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: HomeTabLayer.fade,
  )..addStatusListener(_onStatus);

  /// A page that takes another page's place (1: it is there).
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: HomeTabLayer.fade,
    value: 1,
  );

  /// The pages built in this session, by tab.
  final Map<int, Widget> _pages = {};

  /// The page showing (kept while the layer fades out to Home).
  int _shown = HomeTabs.home;
  bool _covering = false;

  @override
  void initState() {
    super.initState();
    widget.tab.addListener(_onTab);
    if (widget.tab.value != HomeTabs.home) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onTab();
      });
    }
  }

  @override
  void didUpdateWidget(HomeTabLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      oldWidget.tab.removeListener(_onTab);
      widget.tab.addListener(_onTab);
      _onTab();
    }
  }

  @override
  void dispose() {
    widget.tab.removeListener(_onTab);
    _fade.dispose();
    _turn.dispose();
    super.dispose();
  }

  bool get _reduced => MoveraMotion.reduced(context);

  void _onTab() {
    final tab = widget.tab.value;
    if (HomeTabs.pages.contains(tab)) {
      _pages.putIfAbsent(tab, () => widget.pageFor(tab));
      if (_reduced || _shown == HomeTabs.home) {
        _turn.value = 1;
      } else if (_shown != tab) {
        _turn.forward(from: 0);
      }
      setState(() => _shown = tab);
      if (_reduced) {
        _fade.value = 1;
      } else {
        _fade.forward();
      }
    } else if (tab == HomeTabs.home) {
      _report(false);
      // Under a page (Schedule opened from a tab) Home is selected out of
      // sight: no fade to play when that page closes.
      if (_reduced || !TickerMode.valuesOf(context).enabled) {
        _fade.value = 0;
      } else {
        _fade.reverse();
      }
      setState(() {});
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _report(true);
    } else if (status == AnimationStatus.dismissed) {
      _report(false);
      // Home shows again: the session's pages go.
      if (widget.tab.value == HomeTabs.home && mounted) {
        setState(() {
          _pages.clear();
          _shown = HomeTabs.home;
        });
      }
    } else {
      _report(false);
    }
  }

  void _report(bool covering) {
    if (_covering == covering) return;
    // The interceptor below follows [_covering] (see build).
    if (mounted) {
      setState(() => _covering = covering);
    } else {
      _covering = covering;
    }
    widget.onCovering?.call(covering);
  }

  /// [child] out of a soft blur as [by] runs. Nothing is blurred or see
  /// through once it is there: the tree stays the same.
  static Widget _soft(String name, Animation<double> by, Widget child) =>
      AnimatedBuilder(
        animation: by,
        builder: (context, child) {
          final seen = HomeDesign.smooth(by.value);
          final blur = HomeDesign.s(HomeTabLayer.blur) * (1 - seen);
          return Opacity(
            key: ValueKey(name),
            opacity: seen,
            child: ImageFiltered(
              enabled: seen > 0 && seen < 1,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: blur,
                sigmaY: blur,
                tileMode: TileMode.clamp,
              ),
              child: child,
            ),
          );
        },
        child: child,
      );

  /// Keeps the tab pages (and their state) when the interceptor around them
  /// turns on or off (the plugin adds or drops a wrapper around its child).
  final GlobalKey _pagesKey = GlobalKey(debugLabel: 'home-tab-layer-pages');

  @override
  Widget build(BuildContext context) {
    if (_pages.isEmpty) return const SizedBox.shrink();
    final order = [
      for (final t in HomeTabs.pages)
        if (_pages.containsKey(t)) t,
    ];
    final index = order.indexOf(_shown);
    final leaving = widget.tab.value == HomeTabs.home;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: leaving,
        child: _soft(
          'home-tab-layer-fade',
          _fade,
          PointerInterceptor(
            // Owner TestFlight 102 (Activity > Rides): on iOS the interceptor
            // is a native view under the whole tab page; the expanded ride
            // card's Google map (a second native view) inside it made iOS
            // drop everything painted after the map (the ride's details,
            // Rebook / Get help, the next cards), leaving their space white.
            // Same cause as the past-ride sheet (RIDE-DETAILS, 72eea36).
            // Fable's fix: the web keeps it (over the HTML map); elsewhere it
            // intercepts only while the layer fades in or out (Home's map
            // still under it), not once the tab fully covers Home (Home is
            // then offstage and the opaque Listener keeps it untouched).
            intercepting: kIsWeb || !_covering,
            child: Listener(
              key: _pagesKey,
              // Nothing of Home below can be touched while a tab shows.
              behavior: HitTestBehavior.opaque,
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: RiderTabScope(
                  goHome: () => widget.onSelect(HomeTabs.home),
                  child: HorizontalSwipe(
                    onSwipeLeft: HomeTabs.nextOf(_shown) == null
                        ? null
                        : () => widget.onSelect(HomeTabs.nextOf(_shown)!),
                    onSwipeRight: () =>
                        widget.onSelect(HomeTabs.previousOf(_shown)),
                    child: RiderTabBarPage(
                      child: _soft(
                        'home-tab-layer-turn',
                        _turn,
                        IndexedStack(
                          index: index < 0 ? 0 : index,
                          children: [
                            for (final t in order)
                              KeyedSubtree(
                                key: ValueKey('home-tab-layer-page-$t'),
                                child: _pages[t]!,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
