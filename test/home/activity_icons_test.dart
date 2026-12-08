import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
    final hex = RegExp(
      r'#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b',
    ).allMatches(selected).map((m) => m.group(1)!.toUpperCase()).toSet();
    expect(hex, {'000'});
  });

  test('Account icon: every colour is the selected tab blue', () {
    final svg = File(AppAssets.navAccountBlue).readAsStringSync();
    final blue = NativeGlassTabBar.selectedInk
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase();
    final hex = RegExp(
      r'#([0-9A-Fa-f]{6})\b',
    ).allMatches(svg).map((m) => m.group(1)!.toUpperCase()).toSet();
    expect(hex, {blue});
  });

  Future<(ByteData, int)> draw(WidgetTester t, String a, int size) async {
    final png = (await t.runAsync(
      () => NativeGlassTabBar.debugDrawSvg(a, size),
    ))!;
    final img = (await t.runAsync(() async {
      final codec = await ui.instantiateImageCodec(png);
      return (await codec.getNextFrame()).image;
    }))!;
    final bytes = (await t.runAsync(
      () => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba),
    ))!;
    final w = img.width;
    img.dispose();
    return (bytes, w);
  }

  // Fable 5: the 3 thin lines stay 3 separate lines at 1x, 2x and 3x.
  for (final a in [AppAssets.solarActivity, AppAssets.solarActivitySelected]) {
    for (final scale in [1, 2, 3]) {
      testWidgets('3 sharp separate lines: $a @${scale}x', (t) async {
        final (bytes, w) = await draw(t, a, 22 * scale);
        final x = (w * 12.9 / 24).floor();
        var runs = 0;
        var inRun = false;
        for (var y = (w * 10 / 24).floor(); y < (w * 19.5 / 24).ceil(); y++) {
          final on = bytes.getUint8((y * w + x) * 4 + 3) >= 128;
          if (on && !inRun) runs++;
          inRun = on;
        }
        expect(runs, 3, reason: '$a @${scale}x');
      });
    }
  }

  // Fable 6: the Account picture (sent as an original, the same picture
  // selected and unselected) is drawn in exactly the tab blue.
  for (final scale in [1, 2, 3]) {
    testWidgets('Account picture pixels are the tab blue @${scale}x', (
      t,
    ) async {
      final (bytes, _) = await draw(t, AppAssets.navAccountBlue, 22 * scale);
      final blue = NativeGlassTabBar.selectedInk.toARGB32() & 0xFFFFFF;
      var visible = 0;
      for (var i = 0; i < bytes.lengthInBytes ~/ 4; i++) {
        if (bytes.getUint8(i * 4 + 3) < 128) continue;
        visible++;
        final rgb = bytes.getUint32(i * 4, Endian.big) >> 8;
        for (final shift in [16, 8, 0]) {
          final d = ((rgb >> shift) & 0xFF) - ((blue >> shift) & 0xFF);
          expect(d.abs(), lessThanOrEqualTo(2), reason: rgb.toRadixString(16));
        }
      }
      expect(visible, greaterThan(0));
    });
  }

  // Fable 6: the Account picture is used by the tab bar only, so its new
  // blue changes nothing else.
  test('nav_account_blue is used only by Home\'s tab bar', () {
    final users = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('appassets.dart')) continue;
      final src = f.readAsStringSync();
      if (src.contains('navAccountBlue') ||
          src.contains('nav_account_blue')) {
        users.add(f.path);
      }
    }
    expect(users, ['lib/features/home/presentation/home_tab_bar.dart']);
  });
}
