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
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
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

  Future<List<Rect>> barAtStops(WidgetTester t, Finder bar) async {
    final rects = <Rect>[];
    for (var stop = 0; stop < 3; stop++) {
      rects.add(t.getRect(bar));
      await t.tap(find.bySemanticsLabel('Toggle home panel').first);
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    return rects;
  }

  Future<List<Rect>> measure(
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
        expect(find.byType(UiKitView), findsOneWidget);
        expect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
          findsNothing,
        );
      }
      final bar = mode == _Native.created
          ? find.byKey(const ValueKey('native-glass-frame'))
          : find.byKey(const ValueKey('home-tab-bar-surface'));
      return await barAtStops(t, bar);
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
    testWidgets('native frame = today\'s bar at $size inset $inset, 3 stops', (
      t,
    ) async {
      final old = await measure(t, size, inset, _Native.off);
      final glass = await measure(t, size, inset, _Native.created);
      for (var i = 0; i < 3; i++) {
        final o = old[i], n = glass[i];
        // ignore: avoid_print
        print(
          'APPLEBAR $size inset $inset stop $i: old bottomGap '
          '${(size.height - o.bottom).toStringAsFixed(2)} h '
          '${o.height.toStringAsFixed(2)} left ${o.left.toStringAsFixed(2)} '
          'right ${(size.width - o.right).toStringAsFixed(2)} | new bottomGap '
          '${(size.height - n.bottom).toStringAsFixed(2)} h '
          '${n.height.toStringAsFixed(2)} left ${n.left.toStringAsFixed(2)} '
          'right ${(size.width - n.right).toStringAsFixed(2)}',
        );
        expect(n.left, closeTo(o.left, 0.01));
        expect(n.right, closeTo(o.right, 0.01));
        expect(n.top, closeTo(o.top, 0.01));
        expect(n.bottom, closeTo(o.bottom, 0.01));
        expect(n, old[0], reason: 'the bar never moves with the sheet');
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
        height: 62,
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
    await t.pump();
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
}
