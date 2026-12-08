import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// ACTIVITY-TAB (owner 2026-12-08, mockup tab-activity-icon-J-black): the
/// Activity icons are one-colour templates like solarWallet; the Account
/// icon's blue is exactly the selected tab's blue.
void main() {
  for (final a in [AppAssets.solarActivity, AppAssets.solarActivitySelected]) {
    for (final scale in [1.0, 2.0, 3.0]) {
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
          if (bytes.getUint8(i * 4 + 3) < 128) continue;
          visible++;
          colours.add(bytes.getUint32(i * 4, Endian.big) >> 8);
        }
        expect(colours, hasLength(1), reason: '$a colours $colours');
        expect(visible / px, lessThan(0.5));
        expect(visible / px, greaterThan(0.08), reason: 'not empty');
        img.dispose();
      });
    }
  }

  test('activity outline is a currentColor template; selected is #000', () {
    final outline = File(AppAssets.solarActivity).readAsStringSync();
    expect(outline, contains('currentColor'));
    expect(RegExp(r'#[0-9A-Fa-f]{3,6}').hasMatch(outline), isFalse);
    final selected = File(AppAssets.solarActivitySelected).readAsStringSync();
    expect(selected, isNot(contains('currentColor')));
    final hex = RegExp(r'#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b')
        .allMatches(selected)
        .map((m) => m.group(1)!.toUpperCase())
        .toSet();
    expect(hex, {'000'});
  });

  test('Account icon: every colour is the selected tab blue', () {
    final svg = File(AppAssets.navAccountBlue).readAsStringSync();
    final blue = NativeGlassTabBar.selectedInk
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase();
    final hex = RegExp(r'#([0-9A-Fa-f]{6})\b')
        .allMatches(svg)
        .map((m) => m.group(1)!.toUpperCase())
        .toSet();
    expect(hex, {blue});
  });
}
