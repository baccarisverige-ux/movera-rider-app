import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

// Owner 2026-12-07 (prototype): iOS 26+ uses the system tab bar, Android the
// water glass bar, older iOS and web today's bar.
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

Future<void> _pump(WidgetTester t, {required bool water}) async {
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, __) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 340,
              child: AdaptiveGlassTabBar(
                native: (_) =>
                    NativeGlassTabBar(selectedIndex: 0, entries: _entries()),
                fallback: FrostedTabBarSurface(
                  waterGlass: water,
                  child: LiquidGlassNavRow(
                    entries: _entries(),
                    floatingFraction: 1,
                    waterGlass: water,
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
  tearDown(() => NativeGlassTabBar.debugSupported = null);

  testWidgets('Android: the water glass bends the backdrop with a 3D lens', (
    t,
  ) async {
    NativeGlassTabBar.debugSupported = false;
    await _pump(t, water: true);
    expect(find.byKey(const ValueKey('frosted-tab-bar-water')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('liquid-glass-water-bend')),
      findsNWidgets(2),
    );
    expect(find.byKey(const ValueKey('liquid-glass-water-3d')), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
  });

  testWidgets('older iOS / web: today\'s bar, no backdrop filters', (t) async {
    NativeGlassTabBar.debugSupported = false;
    await _pump(t, water: false);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(UiKitView), findsNothing);
  });

  testWidgets('iOS 26+: the system bar platform view is used', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.debugSupported = true;
    await _pump(t, water: false);
    // The UiKitView itself appears once the icons are drawn to PNG
    // (real async, a device-only path); here the system bar is chosen.
    expect(find.byType(LiquidGlassNavRow), findsNothing);
    expect(find.byType(NativeGlassTabBar), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
