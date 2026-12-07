import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// APPLEBAR step 1 (owner "adjust the position"): the system glass bar's
/// frame equals today's Flutter bar (bottom gap, height, side gaps) on the
/// real Home, at all 3 sheet stops. Fable point 1: never an empty hole.
enum _Native { off, created, never }

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
    NativeGlassTabBar.debugResetFailure();
  });
  tearDown(() {
    for (var id = 0; id < 200; id++) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            MethodChannel('movera/glass_tab_bar_$id'),
            null,
          );
    }
    HomeSheetScroll.reportedBarHeight.value = null;
    HomeSheetScroll.reportedBarBottomInset.value = 0;
    NativeGlassTabBar.debugSupported = null;
    NativeGlassTabBar.debugResetFailure();
  });

  /// Lets the real async icon drawing finish (fake and real time in turn).
  Future<void> settleIcons(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
  }

  void fakeViews(WidgetTester t, _Native mode) {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async {
        if (call.method == 'create' && mode == _Native.never) {
          return Completer<Object?>().future; // never answers
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Apple's bar height used for the fake report (pt).
  const appleHeight = 62.0;

  /// UIKit's size report, as the native view sends it (any view id).
  Future<void> nativeMeasured(
    WidgetTester t,
    double h, {
    Map<String, double> glass = const {},
  }) async {
    const codec = StandardMethodCodec();
    for (var id = 0; id < 200; id++) {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'movera/glass_tab_bar_$id',
        codec.encodeMethodCall(
          MethodCall('measured', {'width': 280.0, 'height': h, ...glass}),
        ),
        (_) {},
      );
    }
    await t.pump();
  }

  /// The visible bar inside the view (the view adds clear space above and
  /// at the sides).
  Rect barIn(Rect box) => Rect.fromLTRB(
    box.left + NativeGlassTabBar.margin,
    box.top + NativeGlassTabBar.margin,
    box.right - NativeGlassTabBar.margin,
    box.bottom,
  );

  Rect frameOf(WidgetTester t, Finder bar, bool native) =>
      native ? barIn(t.getRect(bar)) : t.getRect(bar);

  /// A tap on the system bar, as UIKit would send it (any view id).
  Future<void> nativeTap(WidgetTester t, int index) async {
    const codec = StandardMethodCodec();
    for (var id = 0; id < 200; id++) {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'movera/glass_tab_bar_$id',
        codec.encodeMethodCall(MethodCall('tap', index)),
        (_) {},
      );
    }
  }

  /// The bar's frame in every case (owner "and all sheet in all
  /// positions"): Home with the sheet down, middle, full; while the sheet
  /// is dragged; on Payment and Account. (Schedule opens its own page
  /// with no bar, by design.)
  Future<Map<String, Rect>> barEverywhere(
    WidgetTester t,
    Finder bar,
    bool native,
  ) async {
    final rects = <String, Rect>{};
    const stops = ['down', 'middle', 'full'];
    for (final stop in stops) {
      rects['home $stop'] = frameOf(t, bar, native);
      if (stop == 'full') break;
      await t.tap(find.bySemanticsLabel('Toggle home panel').first);
      await settle(t);
    }
    // Back down, then drag the sheet and measure mid-drag.
    await t.tap(find.bySemanticsLabel('Toggle home panel').first);
    await settle(t);
    final where = t.getCenter(find.byKey(const ValueKey('home-where-to')));
    final g = await t.startGesture(where);
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, -20));
      await t.pump(const Duration(milliseconds: 16));
    }
    rects['home dragging'] = frameOf(t, bar, native);
    await g.up();
    await settle(t);
    for (final (i, label) in [(1, 'Payment'), (3, 'Account')]) {
      if (native) {
        await nativeTap(t, i);
      } else {
        await t.tap(find.text(label).last);
      }
      await settle(t);
      if (native) {
        expect(
          t
              .widget<NativeGlassTabBar>(find.byType(NativeGlassTabBar))
              .selectedIndex,
          i,
          reason: 'the fake native tap reached $label',
        );
      }
      rects[label] = frameOf(t, bar, native);
    }
    return rects;
  }

  Future<Map<String, Rect>> measure(
    WidgetTester t,
    Size size,
    double inset,
    _Native mode,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = FakeViewPadding(bottom: inset);
    t.view.viewPadding = FakeViewPadding(bottom: inset);
    addTearDown(t.view.reset);
    NativeGlassTabBar.debugSupported = mode != _Native.off;
    fakeViews(t, mode);
    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      // The icons are drawn to PNG with real async work.
      await settleIcons(t);
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      if (mode == _Native.created) {
        // Until UIKit reports the size, today's bar stays.
        expect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
          findsOneWidget,
        );
        await nativeMeasured(t, appleHeight);
        await settle(t);
        expect(HomeSheetScroll.reportedBarHeight.value, appleHeight);
        expect(find.byType(UiKitView), findsOneWidget);
        expect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
          findsNothing,
        );
      }
      final bar = mode == _Native.created
          ? find.byKey(const ValueKey('native-glass-frame'))
          : find.byKey(const ValueKey('home-tab-bar-surface'));
      return await barEverywhere(t, bar, mode == _Native.created);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 3));
      debugDefaultTargetPlatformOverride = null;
    }
  }

  const phones = <(Size, double)>[
    (Size(402, 874), 34),
    (Size(390, 844), 34),
    (Size(375, 667), 0),
  ];
  for (final (size, inset) in phones) {
    testWidgets('Apple bar: bottom line, centre and side gaps = today\'s '
        'bar at $size inset $inset, every sheet position and tab; height is '
        'Apple\'s own', (t) async {
      final old = await measure(t, size, inset, _Native.off);
      // Today's bar (Android, older iOS, fallback) pinned to main's
      // numbers now that it is anchored by its bottom.
      final main = <double, (double, double, double)>{
        402.0: (42.61, 56.06, 59.17),
        390.0: (42.32, 54.13, 57.41),
        375.0: (26.35, 44.27, 55.20),
      };
      final (gap, h, side) = main[size.width]!;
      for (final o in old.values) {
        expect(size.height - o.bottom, closeTo(gap, 0.01));
        expect(o.height, closeTo(h, 0.01));
        expect(o.left, closeTo(side, 0.01));
        expect(size.width - o.right, closeTo(side, 0.01));
      }
      final glass = await measure(t, size, inset, _Native.created);
      expect(glass.keys, old.keys);
      for (final i in old.keys) {
        final o = old[i]!, n = glass[i]!;
        // ignore: avoid_print
        print(
          'APPLEBAR $size inset $inset $i: old bottomGap '
          '${(size.height - o.bottom).toStringAsFixed(2)} h '
          '${o.height.toStringAsFixed(2)} left ${o.left.toStringAsFixed(2)} '
          'right ${(size.width - o.right).toStringAsFixed(2)} | new bottomGap '
          '${(size.height - n.bottom).toStringAsFixed(2)} h '
          '${n.height.toStringAsFixed(2)} left ${n.left.toStringAsFixed(2)} '
          'right ${(size.width - n.right).toStringAsFixed(2)}',
        );
        expect(n.left, closeTo(o.left, 0.01));
        expect(n.right, closeTo(o.right, 0.01));
        expect(n.center.dx, closeTo(o.center.dx, 0.01));
        // Height is Apple's own (the reported one), growing upward.
        expect(n.height, closeTo(appleHeight, 0.01));
        expect(n.bottom, closeTo(o.bottom, 0.01));
        expect(n, glass['home down'], reason: 'the bar never moves');
        expect(o, old['home down'], reason: 'the old bar never moves');
      }
    });
  }

  // Fallback with a fake native view.
  List<LiquidGlassNavEntry> entries() => [
    for (final l in ['Home', 'Payment', 'Schedule', 'Account'])
      LiquidGlassNavEntry(
        iconAsset: 'assets/icons/solar_home.svg',
        label: l,
        onTap: () {},
      ),
  ];
  const today = SizedBox(key: ValueKey('today-bar'), height: 52);
  Widget bar(int sel) => MaterialApp(
    home: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: 340,
        child: NativeGlassTabBar(
          selectedIndex: sel,
          entries: entries(),
          fallback: today,
        ),
      ),
    ),
  );

  testWidgets('while the view is being made, today\'s bar shows (no hole)', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.never);
    await t.pumpWidget(bar(0));
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('view never created -> today\'s bar, and it stays', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.never);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await t.pump(NativeGlassTabBar.createTimeout);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    expect(find.byType(UiKitView), findsNothing);
    // A new bar this session does not try the native view again.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(bar(1));
    await settleIcons(t);
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('channel throws -> today\'s bar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await nativeMeasured(t, appleHeight);
    expect(find.byType(UiKitView), findsOneWidget);
    expect(find.byKey(const ValueKey('today-bar')), findsNothing);
    final id = t.widget<UiKitView>(find.byType(UiKitView));
    expect(id, isNotNull);
    // Every per-view channel throws.
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (_) async => throw PlatformException(code: 'gone'),
      );
    }
    await t.pumpWidget(bar(1)); // selection change -> "select" throws
    await t.pump();
    await t.pump();
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    expect(find.byType(UiKitView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('view created late after the fallback -> no late swap', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final answer = Completer<Object?>();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) => call.method == 'create' ? answer.future : Future.value(),
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await t.pump(NativeGlassTabBar.createTimeout);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    answer.complete(null); // the view arrives late
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    expect(find.byType(UiKitView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('while the view is made, the hidden native bar takes no taps '
      'and is not read out', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.never);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    final view = find.byType(UiKitView);
    expect(view, findsOneWidget);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    expect(
      t
          .widget<IgnorePointer>(
            find.ancestor(of: view, matching: find.byType(IgnorePointer)).first,
          )
          .ignoring,
      isTrue,
    );
    expect(
      t
          .widget<ExcludeSemantics>(
            find
                .ancestor(of: view, matching: find.byType(ExcludeSemantics))
                .first,
          )
          .excluding,
      isTrue,
    );
    // Today's bar itself is not blocked.
    final today = find.byKey(const ValueKey('today-bar'));
    for (final w in t.widgetList<IgnorePointer>(
      find.ancestor(of: today, matching: find.byType(IgnorePointer)),
    )) {
      expect(w.ignoring, isFalse);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a channel error after the bar is disposed (log out) does not '
      'count: built again -> still the native bar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          throw MissingPluginException('view gone');
        },
      );
    }
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await nativeMeasured(t, appleHeight);
    expect(find.byType(UiKitView), findsOneWidget);
    expect(find.byKey(const ValueKey('today-bar')), findsNothing);
    await t.pumpWidget(bar(1)); // "select" in flight
    await t.pumpWidget(const SizedBox()); // Home disposed
    await t.pump(const Duration(milliseconds: 300)); // ... then it throws
    await t.pumpWidget(bar(0)); // Home built again
    await settleIcons(t);
    await nativeMeasured(t, appleHeight);
    expect(find.byType(UiKitView), findsOneWidget);
    expect(find.byKey(const ValueKey('today-bar')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('report arrives -> the box follows (bar + 12 pt clear space '
      'above and at the sides), bottom line and centre stay', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    final frame = find.byKey(const ValueKey('native-glass-frame'));
    final before = t.getRect(frame);
    await nativeMeasured(t, 83);
    final after = t.getRect(frame);
    expect(after.height, 83 + NativeGlassTabBar.margin);
    expect(
      after.width,
      closeTo(340 * 0.84 + 2 * NativeGlassTabBar.margin, 1e-6),
    );
    expect(after.bottom, before.bottom);
    expect(after.center.dx, before.center.dx);
    expect(find.byKey(const ValueKey('today-bar')), findsNothing);
    // A later report (text size, rotation) moves the box again.
    await nativeMeasured(t, 70);
    expect(t.getRect(frame).height, 70 + NativeGlassTabBar.margin);
    expect(t.getRect(frame).bottom, before.bottom);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('view created but no size report -> today\'s bar after the '
      'timer', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    expect(find.byType(UiKitView), findsOneWidget);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    await t.pump(NativeGlassTabBar.createTimeout);
    await t.pump();
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byKey(const ValueKey('today-bar')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the clear margin takes no touches; the bar does', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await nativeMeasured(t, appleHeight);
    final box = t.getRect(find.byKey(const ValueKey('native-glass-frame')));
    final view = t.renderObject(find.byType(UiKitView));
    bool hits(Offset p) =>
        t.hitTestOnBinding(p).path.any((e) => e.target == view);
    const m = NativeGlassTabBar.margin;
    expect(hits(barIn(box).center), isTrue);
    expect(hits(Offset(box.center.dx, box.top + m / 2)), isFalse);
    expect(hits(Offset(box.left + m / 2, box.bottom - 5)), isFalse);
    expect(hits(Offset(box.right - m / 2, box.bottom - 5)), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('one bar-height source: the reported height moves the sheet\'s '
      'content end and low/middle rise by the same amount', (t) async {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(builder: (_, __) => const SizedBox()),
    );
    final end0 = HomeSheetScroll.contentEndFromBottom(34);
    final rise0 = HomeSheetScroll.barRise(34);
    final old = HomeSheetScroll.barVisible * ResSize.h;
    HomeSheetScroll.reportedBarHeight.value = 62;
    expect(
      HomeSheetScroll.contentEndFromBottom(34) - end0,
      closeTo(62 - old, 1e-9),
    );
    expect(HomeSheetScroll.barRise(34) - rise0, closeTo(62 - old, 1e-9));
    HomeSheetScroll.reportedBarHeight.value = null;
    expect(HomeSheetScroll.contentEndFromBottom(34), end0);
  });

  for (final h in [49.0, 64.0, 83.0]) {
    testWidgets('measured $h: the widget is the view\'s size; a tap 2 pt '
        'under the bar top reaches the view', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      fakeViews(t, _Native.created);
      await t.pumpWidget(bar(0));
      await settleIcons(t);
      await nativeMeasured(t, h);
      final box = t.getRect(find.byKey(const ValueKey('native-glass-frame')));
      final slot = t.getRect(find.byType(NativeGlassTabBar));
      expect(slot.height, h + NativeGlassTabBar.margin);
      expect(slot.top, box.top);
      final view = t.renderObject(find.byType(UiKitView));
      final top = barIn(box).top;
      expect(
        t
            .hitTestOnBinding(Offset(box.center.dx, top + 2))
            .path
            .any((e) => e.target == view),
        isTrue,
      );
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('Dart asks for the size right after creation ("measure"); the '
      'answer shows the bar without any push', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    final asked = <int>[];
    addTearDown(() {
      for (var id = 0; id < 200; id++) {
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('movera/glass_tab_bar_$id'),
          null,
        );
      }
    });
    for (var id = 0; id < 200; id++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$id'),
        (call) async {
          if (call.method != 'measure') return null;
          asked.add(id);
          return {'width': 285.6, 'height': 64.0};
        },
      );
    }
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    await t.pump();
    expect(asked, hasLength(1));
    expect(find.byKey(const ValueKey('today-bar')), findsNothing);
    expect(
      t.getRect(find.byKey(const ValueKey('native-glass-frame'))).height,
      64 + NativeGlassTabBar.margin,
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('before the size arrives the native bar is not seen (no '
      'ghost under today\'s bar)', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    fakeViews(t, _Native.created);
    await t.pumpWidget(bar(0));
    await settleIcons(t);
    final op = t.widget<Opacity>(
      find
          .ancestor(of: find.byType(UiKitView), matching: find.byType(Opacity))
          .first,
    );
    expect(op.opacity, NativeGlassTabBar.hiddenOpacity);
    await nativeMeasured(t, 64);
    final shown = t.widget<Opacity>(
      find
          .ancestor(of: find.byType(UiKitView), matching: find.byType(Opacity))
          .first,
    );
    expect(shown.opacity, 1);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  });

  for (final (size, inset) in phones) {
    testWidgets('glass rect reported: the GLASS bottom is on the old line at '
        '$size, the frame hangs lower; touch and sheet height = the glass', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(t.view.reset);
      NativeGlassTabBar.debugSupported = true;
      fakeViews(t, _Native.created);
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        await settleIcons(t);
        final oldGap = HomeSheetScroll.barGap(inset);
        await nativeMeasured(
          t,
          83,
          glass: const {'capsuleTop': 0, 'capsuleHeight': 62},
        );
        await settle(t);
        final box = t.getRect(find.byKey(const ValueKey('native-glass-frame')));
        final glassBottom = box.bottom - 21;
        expect(size.height - glassBottom, closeTo(oldGap, 0.01));
        expect(box.height, 83 + NativeGlassTabBar.margin);
        expect(HomeSheetScroll.reportedBarHeight.value, 62);
        expect(HomeSheetScroll.reportedBarBottomInset.value, 21);
        final view = t.renderObject(find.byType(UiKitView));
        bool hits(Offset p) =>
            t.hitTestOnBinding(p).path.any((e) => e.target == view);
        expect(hits(Offset(box.center.dx, glassBottom - 2)), isTrue);
        expect(hits(Offset(box.center.dx, glassBottom + 5)), isFalse);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 3));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
