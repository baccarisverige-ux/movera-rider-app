import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/lens_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';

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
  testWidgets('rest: see-through grey bubble (15 %) inside the bar, no lens', (
    t,
  ) async {
    await _pump(t);
    final bubble = t.widget<DecoratedBox>(
      find.byKey(const ValueKey('lens-tab-bubble')),
    );
    expect((bubble.decoration as BoxDecoration).color, const Color(0x263C465A));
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
      NativeGlassTabBar.enabled = true;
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
      NativeGlassTabBar.enabled = true;
      NativeGlassTabBar.debugSupported = true;
      NativeGlassTabBar.debugMarkFailed();
      expect(NativeGlassTabBar.inUse, isFalse);
      await pumpAdaptive(t);
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(LensTabBar), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('TF120', () {
    test('landing is ~20% faster than the old 150 ms (travel unchanged)', () {
      expect(LensTabBar.landTime.inMilliseconds, 120);
      expect(LensTabBar.landTime.inMilliseconds / 150, closeTo(0.8, 0.001));
      expect(LensTabBar.landAfter.inMilliseconds, 280);
      expect(LensTabBar.glide.stiffness, 196);
    });

    test('white shrunk bar is 12% bigger', () {
      expect(
        (1 - 2 * LensTabBar.shrunkBarInset) / (1 - 2 * 0.165),
        closeTo(1.12, 0.01),
      );
      expect(
        LensTabBar.bandAlpha(LensTabBar.shrunkBarInset),
        closeTo(0.5, 1e-9),
      );
    });

    test('shrink and band falloff are continuous and monotonic', () {
      double prevS = LensTabBar.shrinkAt(0), prevB = LensTabBar.bandAlpha(0);
      expect(prevS, 1);
      for (var i = 1; i <= 1000; i++) {
        final x = i / 1000;
        final s = LensTabBar.shrinkAt(x);
        final b = LensTabBar.bandAlpha(x * 0.3);
        expect(s, lessThanOrEqualTo(prevS + 1e-12));
        expect(b, lessThanOrEqualTo(prevB + 1e-12));
        expect((s - prevS).abs(), lessThan(0.002));
        expect((b - prevB).abs(), lessThan(0.01));
        prevS = s;
        prevB = b;
      }
      expect(LensTabBar.shrinkAt(1), 0);
    });

    test('drag stretch grows with speed (capped)', () {
      var prev = -1.0;
      for (final v in [0.0, 2.0, 5.0, 10.0, 15.0]) {
        final s = LensTabBar.stretchFor(v);
        expect(s, greaterThan(prev));
        prev = s;
      }
      expect(LensTabBar.stretchFor(-10), LensTabBar.stretchFor(10));
      expect(LensTabBar.stretchFor(1000), LensTabBar.maxStretch);
    });

    test('swell overshoots softly and settle wobbles once, then rests', () {
      final peak = [
        for (var i = 0; i < 100; i++) LensTabBar.swellAt(i / 1000),
      ].reduce(math.max);
      expect(peak, inInclusiveRange(0.02, 0.06));
      expect(LensTabBar.swellAt(0.3).abs(), lessThan(0.001));
      expect(LensTabBar.settleAt(0.31), 0);
    });

    testWidgets('rest: tighter icon-label stack, Activity icon 0.95x', (
      t,
    ) async {
      await _pump(t);
      double stack(String label) {
        final item = find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first;
        final icon = t.getRect(
          find.descendant(of: item, matching: find.byType(AppIconAsset)),
        );
        final text = t.getRect(find.text(label));
        return text.bottom - icon.top;
      }

      double iconW(String label) => t
          .getSize(
            find.descendant(
              of: find
                  .ancestor(of: find.text(label), matching: find.byType(Column))
                  .first,
              matching: find.byType(AppIconAsset),
            ),
          )
          .width;
      // ~105 px@3x (Apple), was ~126.
      expect(stack('Payment') * 3, inInclusiveRange(95, 112));
      expect(iconW('Activity') / iconW('Payment'), closeTo(0.95, 0.005));
    });

    testWidgets('owner: tapping a tab never vibrates (no haptics)', (t) async {
      final calls = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          calls.add(c.method);
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _pump(t);
      for (final l in ['Payment', 'Activity', 'Account', 'Home']) {
        await t.tap(find.text(l));
        await t.pumpAndSettle();
      }
      expect(calls.where((m) => m.startsWith('HapticFeedback')), isEmpty);
    });
  });

  group('TF121', () {
    test('thin rim light 0.25 (no white outer ring)', () {
      expect(LensTabBar.rimLight, 0.25);
    });

    test('ONE grey band: no outer fringe ring before the band', () async {
      const w = 400.0, h = 100.0;
      const bg = Color(0xFF808080);
      final rr = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(h / 2),
      );
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = bg);
      LensEdgePainter(
        rr: _rr,
        lift: 1,
        solidLeft: 1,
        solidRight: 1,
      ).paint(c, const Size(w, h));
      final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
      final data = (await img.toByteData())!;
      int red(int y) => data.getUint8((y * w.toInt() + w ~/ 2) * 4);
      expect(rr.outerRect, _rr.outerRect);
      // Rim pixel: only a thin light (25% white), not a solid white line.
      expect(red(0), lessThan(0x80 + 0.4 * (255 - 0x80)));
      // Where the old outer fringes were (2-3% in): plain background.
      expect((red(2) - 0x80).abs(), lessThanOrEqualTo(3));
      // The band (grey 225) shows inside.
      expect(red(7), greaterThan(0xC0));
    });
  });

  testWidgets('lens content is clipped exactly inside the lens shape', (
    t,
  ) async {
    await _pump(t);
    final g = await t.startGesture(t.getCenter(find.text('Home')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final lens = find.byKey(const ValueKey('lens-tab-lens'));
    final painter =
        t
                .widget<CustomPaint>(
                  find.byKey(const ValueKey('lens-tab-edge')),
                )
                .painter!
            as LensEdgePainter;
    final rect = painter.rr.outerRect;
    final paths = t.widgetList<ClipPath>(
      find.descendant(of: lens, matching: find.byType(ClipPath)),
    );
    expect(paths, isNotEmpty);
    for (final p in paths) {
      final b = p.clipper!.getClip(Size.zero).getBounds();
      expect(rect.inflate(0.01).contains(b.topLeft), isTrue);
      expect(rect.inflate(0.01).contains(b.bottomRight), isTrue);
    }
    final rrects = t.widgetList<ClipRRect>(
      find.descendant(of: lens, matching: find.byType(ClipRRect)),
    );
    for (final r in rrects) {
      expect(r.clipper!.getClip(Size.zero), painter.rr);
    }
    await g.up();
    await t.pumpAndSettle();
  });
}

final _rr = RRect.fromRectAndRadius(
  const Rect.fromLTWH(0, 0, 400, 100),
  const Radius.circular(50),
);
