import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// FOLLOWING-A-PLAN point 14 (B17): the iPhone tab bar drawn wrong. Apple's
/// bar is made again when the rider comes back to the app (after it was in
/// the background); today's bar covers the slot meanwhile; the same look.
/// APPLEBAR step 3 (safety pieces on the first bar, no size or position
/// change): today's bar while the system bar is made and after a failure;
/// error rules; the hidden bar takes no taps and is not read out; switch.
void main() {
  setUp(NativeGlassTabBar.debugResetFailure);
  tearDown(() {
    for (var id = 0; id < 200; id++) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            MethodChannel('movera/glass_tab_bar_$id'),
            null,
          );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
    NativeGlassTabBar.debugSupported = null;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugResetFailure();
    debugDefaultTargetPlatformOverride = null;
  });

  const today = SizedBox(key: ValueKey('today-bar'), height: 52);
  final view = find.byType(UiKitView);
  final todayBar = find.byKey(const ValueKey('today-bar'));
  final ground = find.byKey(const ValueKey('glass-bar-ground'));

  Widget bar(int sel) => MaterialApp(
    home: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: 340,
        height: 62,
        child: AdaptiveGlassTabBar(
          native: (_) => GlassBarGround(
            origin: Offset.zero,
            child: NativeGlassTabBar(
              selectedIndex: sel,
              fallback: today,
              entries: [
                for (final l in ['Home', 'Payment'])
                  LiquidGlassNavEntry(
                    iconAsset: 'assets/icons/solar_home.svg',
                    label: l,
                    onTap: () {},
                  ),
              ],
            ),
          ),
          fallback: today,
        ),
      ),
    ),
  );

  /// A fake native measure: an 83 pt bar pinned to the bottom of the slot,
  /// its glass from y 772 (window 874).
  const measure = <String, Object?>{
    'windowHeight': 874.0,
    'barX': 0.0,
    'barY': 760.0,
    'barW': 340.0,
    'barH': 83.0,
    'glassX': 4.0,
    'glassY': 772.0,
    'glassW': 332.0,
    'glassH': 62.0,
    'viewX': 0.0,
    'viewY': 781.0,
    'viewW': 340.0,
    'viewH': 62.0,
    'glassFound': 1.0,
  };

  void answerMeasure(WidgetTester t) {
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) async => call.method == 'measure' ? measure : null,
      );
    }
  }

  void views(WidgetTester t, Future<Object?> Function() create) {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) => call.method == 'create' ? create() : Future.value(),
    );
    answerMeasure(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(NativeGlassTabBar.hardTimeout);
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> icons(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
  }

  testWidgets('back from the background: the system bar is made again', (
    t,
  ) async {
    var created = 0;
    views(t, () async {
      created++;
      return null;
    });
    await t.pumpWidget(bar(1));
    await icons(t);
    expect(created, 1);
    expect(todayBar, findsNothing);
    expect(ground, findsOneWidget);

    // The rider leaves the app and comes back.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    // A new view, today's bar on top until it is measured, and never the
    // white ground of Apple's bar with it (two white bars).
    expect(todayBar, findsOneWidget);
    expect(ground, findsNothing);
    expect(NativeGlassTabBar.glassRect.value, isNotNull); // the touch hole
    await icons(t);
    expect(created, 2);
    expect(view, findsOneWidget);
    expect(todayBar, findsNothing);
    expect(ground, findsOneWidget);
    expect(t.getSize(view), const Size(340, 62));
    await end(t);
    expect(NativeGlassTabBar.glassShown.value, isFalse);
  });

  testWidgets('only inactive (Control Center, a call banner): no new bar', (
    t,
  ) async {
    var created = 0;
    views(t, () async {
      created++;
      return null;
    });
    await t.pumpWidget(bar(0));
    await icons(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await icons(t);
    expect(created, 1);
    expect(todayBar, findsNothing);
    await end(t);
  });

  testWidgets('back from the background: the new bar has the tab chosen now', (
    t,
  ) async {
    final selected = <Object?>[];
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async {
        if (call.method == 'create') {
          final a = call.arguments as Map;
          final bytes = a['params'] as Uint8List;
          final p = const StandardMessageCodec().decodeMessage(
            ByteData.sublistView(bytes),
          );
          selected.add((p as Map)['selected']);
        }
        return null;
      },
    );
    answerMeasure(t);
    await t.pumpWidget(bar(0));
    await icons(t);
    // The rider picks the second tab, then leaves and comes back.
    await t.pumpWidget(bar(1));
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await icons(t);
    expect(selected, [0, 1]);
    await end(t);
  });
}
