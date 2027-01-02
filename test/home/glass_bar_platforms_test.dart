import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

// Owner 2026-12-07 (prototype): iOS 26+ uses the system tab bar, Android, older iOS and web today's bar.
List<LiquidGlassNavEntry> _entries() => [
  for (final (icon, label) in [
    (AppAssets.solarHome, 'Home'),
    (AppAssets.solarWallet, 'Payment'),
    (AppAssets.solarCalendar, 'Schedule'),
    (AppAssets.navAccountBlue, 'Account'),
  ])
    LiquidGlassNavEntry(
      iconAsset: icon,
      label: label,
      tintIcon: label != 'Account',
      selects: label != 'Schedule',
      onTap: () {},
    ),
];

Future<void> _pump(WidgetTester t) async {
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, __) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 340,
              child: AdaptiveGlassTabBar(
                native: (_) => NativeGlassTabBar(
                  selectedIndex: 0,
                  entries: _entries(),
                  fallback: const SizedBox(),
                ),
                fallback: FrostedTabBarSurface(
                  child: LiquidGlassNavRow(
                    entries: _entries(),
                    floatingFraction: 1,
                  ),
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

void main() {
  tearDown(() {
    NativeGlassTabBar.debugSupported = null;
    NativeGlassTabBar.enabled = false;
  });

  testWidgets('older iOS, Android, web: today\'s bar, no backdrop filters', (
    t,
  ) async {
    NativeGlassTabBar.debugSupported = false;
    await _pump(t);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(UiKitView), findsNothing);
  });

  // Owner 2027-01-02 ("Build all screens and animations"): the drawn bar with
  // the sliding bubble on every phone; Apple's bar stays in the code, unused.
  testWidgets('iOS 26+ as the app is: the drawn bar', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.debugSupported = true;
    expect(NativeGlassTabBar.enabled, isFalse);
    expect(NativeGlassTabBar.inUse, isFalse);
    await _pump(t);
    expect(find.byType(LiquidGlassNavRow), findsOneWidget);
    expect(find.byType(UiKitView), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS 26+, switched on: the system bar platform view is used', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    await _pump(t);
    // The UiKitView itself appears once the icons are drawn to PNG
    // (real async, a device-only path); here the system bar is chosen.
    expect(find.byType(LiquidGlassNavRow), findsNothing);
    expect(find.byType(NativeGlassTabBar), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
