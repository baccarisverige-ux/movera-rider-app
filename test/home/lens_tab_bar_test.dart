import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/lens_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// LENS-BAR (owner approved mockup 2026-12-13): the Flutter tab bar's rest
/// bubble, lifted lens, glide, slide and backup paths.
const _labels = ['Home', 'Payment', 'Activity', 'Account'];

List<LiquidGlassNavEntry> _entries(void Function(int) onTap) => [
  for (final (i, (outline, filled)) in const [
    (AppAssets.navHomeOutline, AppAssets.navHomeFilled),
    (AppAssets.navCardOutline, AppAssets.navCardFilled),
    (AppAssets.navActivityClock, AppAssets.navActivityClockFilled),
    (AppAssets.navAccountOutline, AppAssets.navAccountFilled),
  ].indexed)
    LiquidGlassNavEntry(
      iconAsset: outline,
      selectedIconAsset: filled,
      selectedIconInColor: true,
      label: _labels[i],
      onTap: () => onTap(i),
    ),
];

class _Host extends StatefulWidget {
  const _Host({this.reduced = false});
  final bool reduced;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int selected = 0;
  final taps = <int>[];
  @override
  Widget build(BuildContext context) => MoveraScreenUtilInit(
    builder: (_, __) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(402, 874),
          disableAnimations: widget.reduced,
        ),
        child: Scaffold(
          backgroundColor: const Color(0xFFEFF0F2),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 40),
              child: SizedBox(
                width: 342,
                height: 62,
                child: LensTabBar(
                  surfaceKey: const ValueKey('surface'),
                  barWidth: 295,
                  selectedIndex: selected,
                  entries: _entries((i) {
                    taps.add(i);
                    setState(() => selected = i);
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

LensTabBarState _state(WidgetTester t) =>
    t.state<LensTabBarState>(find.byType(LensTabBar));

Future<_HostState> _pump(WidgetTester t, {bool reduced = false}) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_Host(reduced: reduced));
  await t.pump();
  return t.state<_HostState>(find.byType(_Host));
}

void main() {
  testWidgets('rest: grey bubble rgb(231,232,233) inside the bar, no lens', (
    t,
  ) async {
    await _pump(t);
    final bubble = t.widget<DecoratedBox>(
      find.byKey(const ValueKey('lens-tab-bubble')),
    );
    expect((bubble.decoration as BoxDecoration).color, const Color(0xFFE7E8E9));
    expect(find.byKey(const ValueKey('lens-tab-lens')), findsNothing);
    expect(find.byKey(const ValueKey('lens-tab-edge')), findsNothing);
    final bar = t.getRect(find.byKey(const ValueKey('surface')));
    final b = t.getRect(find.byKey(const ValueKey('lens-tab-bubble')));
    expect(bar.width, closeTo(295, 0.01));
    expect(bar.contains(b.topLeft) && bar.contains(b.bottomRight), isTrue);
    expect(_state(t).barScale, 1);
    // The old ring/bubble widgets are gone from this bar.
    expect(find.byType(LiquidGlassNavRow), findsNothing);
    expect(find.byType(FrostedTabBarSurface), findsNothing);
  });

  testWidgets('press lifts the lens within 50 ms and the bar grows 5%', (
    t,
  ) async {
    await _pump(t);
    final g = await t.startGesture(t.getCenter(find.text('Home')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 25));
    await t.pump(const Duration(milliseconds: 30));
    expect(_state(t).lift, 1);
    expect(_state(t).barScale, closeTo(1.05, 1e-9));
    expect(find.byKey(const ValueKey('lens-tab-lens')), findsOneWidget);
    // The lens is taller than the bar (sticks out above and below).
    final bar = t.getRect(find.byKey(const ValueKey('surface')));
    final edge = t.widget<CustomPaint>(
      find.byKey(const ValueKey('lens-tab-edge')),
    );
    final painter = edge.painter! as LensEdgePainter;
    expect(painter.rr.height, greaterThan(bar.height / 1.05));
    // Lens on Home: its left end reaches past the bar's end (solid), its
    // right end lies over the bar (see-through).
    expect(painter.solidLeft, 1);
    expect(painter.solidRight, lessThan(0.5));
    await g.up();
    await t.pumpAndSettle();
    expect(_state(t).lift, 0);
    expect(_state(t).barScale, 1);
  });

  testWidgets('tap glides the lens (overshoot ~1-2%) and selects the tab', (
    t,
  ) async {
    final host = await _pump(t);
    await t.tap(find.text('Account'));
    expect(host.taps, [3]);
    // Mid-move: nothing outside the lens is blue, Home not shown selected.
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final s = _state(t);
    expect(s.moving, isTrue);
    expect(s.position, inInclusiveRange(0.3, 2.8));
    var peak = 0.0;
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 8));
      peak = peak > s.position ? peak : s.position;
    }
    expect(peak, greaterThan(3.0));
    expect(peak, lessThan(3.0 + 3 * 0.025));
    await t.pumpAndSettle();
    expect(s.position, 3);
    expect(s.shownIndex, 3);
    expect(s.lift, 0);
    final bubble = t.getRect(find.byKey(const ValueKey('lens-tab-bubble')));
    expect(bubble.center.dx, closeTo(t.getCenter(find.text('Account')).dx, 1));
    // A second glide after the bar went idle starts at once too.
    await t.tap(find.text('Home'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(s.position, lessThan(2));
    await t.pumpAndSettle();
    expect(s.shownIndex, 0);
  });

  testWidgets('a selection from outside (content swipe) glides there', (
    t,
  ) async {
    final host = await _pump(t);
    // ignore: invalid_use_of_protected_member
    host.setState(() => host.selected = 2);
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(_state(t).position, inExclusiveRange(0.2, 2));
    await t.pumpAndSettle();
    expect(_state(t).position, 2);
    expect(_state(t).shownIndex, 2);
  });

  testWidgets('slide carries the lens and snaps to the nearest tab', (t) async {
    final host = await _pump(t);
    final from = t.getCenter(find.text('Home'));
    final payment = t.getCenter(find.text('Payment')).dx;
    final activity = t.getCenter(find.text('Activity')).dx;
    final g = await t.startGesture(from);
    await t.pump(const Duration(milliseconds: 16));
    // Stop a little past Payment, nearer Payment than Activity.
    final stop = payment + (activity - payment) * 0.3;
    const steps = 12;
    for (var i = 1; i <= steps; i++) {
      await g.moveTo(Offset(from.dx + (stop - from.dx) * i / steps, from.dy));
      await t.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(_state(t).lift, 1);
    expect(_state(t).position, inInclusiveRange(1.0, 1.5));
    await g.up();
    await t.pumpAndSettle();
    expect(host.taps, [1]);
    expect(_state(t).position, 1);
    expect(_state(t).shownIndex, 1);
  });

  testWidgets('reduce motion: the selection snaps, no lens', (t) async {
    final host = await _pump(t, reduced: true);
    await t.tap(find.text('Activity'));
    await t.pump();
    expect(host.taps, [2]);
    expect(_state(t).position, 2);
    expect(_state(t).shownIndex, 2);
    expect(find.byKey(const ValueKey('lens-tab-lens')), findsNothing);
    await t.pump(const Duration(milliseconds: 16));
    expect(find.byKey(const ValueKey('lens-tab-lens')), findsNothing);
  });

  group('platform choice', () {
    tearDown(() {
      NativeGlassTabBar.debugSupported = null;
      NativeGlassTabBar.debugForceFallback = null;
      NativeGlassTabBar.debugResetFailure();
    });

    Future<void> pumpAdaptive(WidgetTester t) async {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) => MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 342,
                  height: 62,
                  child: AdaptiveGlassTabBar(
                    native: (_) => NativeGlassTabBar(
                      selectedIndex: 0,
                      entries: _entries((_) {}),
                      fallback: LensTabBar(
                        selectedIndex: 0,
                        entries: _entries((_) {}),
                      ),
                    ),
                    fallback: LensTabBar(
                      selectedIndex: 0,
                      entries: _entries((_) {}),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump();
    }

    testWidgets('the force flag picks the Flutter bar on iOS 26', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      NativeGlassTabBar.debugSupported = true;
      expect(NativeGlassTabBar.forceFallbackDefine, isFalse);
      await pumpAdaptive(t);
      expect(find.byType(NativeGlassTabBar), findsOneWidget);
      NativeGlassTabBar.debugForceFallback = true;
      expect(NativeGlassTabBar.inUse, isFalse);
      await pumpAdaptive(t);
      await t.pumpWidget(const SizedBox());
      await pumpAdaptive(t);
      expect(find.byType(NativeGlassTabBar), findsNothing);
      expect(find.byType(LensTabBar), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a failed system bar falls back to the Flutter bar', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      NativeGlassTabBar.debugSupported = true;
      NativeGlassTabBar.debugMarkFailed();
      expect(NativeGlassTabBar.inUse, isFalse);
      await pumpAdaptive(t);
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(LensTabBar), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
