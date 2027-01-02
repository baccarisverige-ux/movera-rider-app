import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// APPLEBAR icons v2 (owner 2026-12-08, applebar-icons-mockup-v2-approved):
/// Home, Payment, Schedule: today's outlines (grey templates) and a
/// selected picture with one filled part (a systemBlue template); Account
/// exactly as on 4be92469 (its own blue picture, no selected picture).
void main() {
  tearDown(() {
    NativeGlassTabBar.debugSupported = null;
    debugDefaultTargetPlatformOverride = null;
  });

  const selectedSvgs = [
    AppAssets.solarHomeSelected,
    AppAssets.solarWalletSelected,
    AppAssets.solarCalendarSelected,
    // ACTIVITY-TAB (owner 2026-12-08): the Activity tab's selected picture.
    AppAssets.solarActivitySelected,
    // Owner 2026-12-09: the tab bar's 1.07x Payment picture.
    AppAssets.solarWalletTabSelected,
  ];

  // Fable: each selected picture, drawn as the bar draws it (1x/2x/3x),
  // has one colour among its visible pixels (the glass stencils it, so a
  // second colour would be lost) and covers under about half its box.
  for (final scale in [1.0, 2.0, 3.0]) {
    for (final a in selectedSvgs) {
      testWidgets('one colour, under half the box: $a @${scale}x', (t) async {
        final png = (await t.runAsync(
          () => NativeGlassTabBar.debugDrawSvg(a, (22 * scale).round()),
        ))!;
        final img = (await t.runAsync(() async {
          final codec = await ui.instantiateImageCodec(png);
          return (await codec.getNextFrame()).image;
        }))!;
        final bytes = (await t.runAsync(
          () => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba),
        ))!;
        final colours = <int>{};
        var visible = 0;
        final px = bytes.lengthInBytes ~/ 4;
        for (var i = 0; i < px; i++) {
          final alpha = bytes.getUint8(i * 4 + 3);
          if (alpha < 128) continue;
          visible++;
          colours.add(bytes.getUint32(i * 4, Endian.big) >> 8);
        }
        expect(colours, hasLength(1), reason: '$a colours $colours');
        expect(visible / px, lessThan(0.5));
        img.dispose();
      });
    }
  }

  testWidgets('selected pictures sent as systemBlue templates; Account has '
      'none (4be92469)', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
    await t.pumpWidget(
      MaterialApp(
        home: NativeGlassTabBar(
          fallback: const SizedBox(),
          selectedIndex: 0,
          entries: [
            LiquidGlassNavEntry(
              iconAsset: AppAssets.solarHome,
              selectedIconAsset: AppAssets.solarHomeSelected,
              label: 'Home',
              onTap: () {},
            ),
            LiquidGlassNavEntry(
              iconAsset: AppAssets.navAccountBlue,
              tintIcon: false,
              label: 'Account',
              onTap: () {},
            ),
          ],
        ),
      ),
    );
    for (var i = 0; i < 20 && find.byType(UiKitView).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    final p =
        t.widget<UiKitView>(find.byType(UiKitView)).creationParams
            as Map<String, Object?>;
    expect(p['template'], [true, false]);
    final sel = p['selectedIcons']! as List;
    expect(sel, hasLength(2));
    expect((sel[0] as Uint8List).isNotEmpty, isTrue);
    expect((sel[1] as Uint8List).isEmpty, isTrue); // UIKit uses the normal
    expect(p['selectedTemplate'], [true, false]);
    expect(p['selectedInkSystemBlue'], isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(NativeGlassTabBar.hardTimeout);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      null,
    );
    debugDefaultTargetPlatformOverride = null;
  });
}
