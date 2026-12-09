import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// ACTIVITY-TAB (owner 2026-12-08, mockup tab-activity-icon-J-black): the
/// Activity icons are one-colour templates like solarWallet; the Account
/// icon's blue is exactly the selected tab's blue.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  // Owner 2026-12-09 (tab-icons-final-4): old "selected is #000, same
  // outline" -> both are one-colour currentColor templates (the system bar
  // tints the selected one blue), and they are different pictures.
  test('activity outline and selected are currentColor templates', () async {
    final outline = await rootBundle.loadString(AppAssets.solarActivity);
    final selected = await rootBundle.loadString(
      AppAssets.solarActivitySelected,
    );
    for (final svg in [outline, selected]) {
      expect(svg, contains('currentColor'));
      expect(RegExp(r'#[0-9A-Fa-f]{3,6}').hasMatch(svg), isFalse);
    }
    expect(selected, isNot(outline));
  });

  test('Account icon: every colour is the selected tab blue', () async {
    final svg = await rootBundle.loadString(AppAssets.navAccountBlue);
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
  // Fable 5, owner 2026-12-09 icons: old "3 sharp lines" -> the outline's
  // 2 lines stay 2 separate sharp lines, and the selected picture's check
  // is one stroke there, at 1x, 2x and 3x.
  for (final (a, x24, want) in [
    (AppAssets.solarActivity, 10.5, 2),
    (AppAssets.solarActivitySelected, 12.5, 1),
  ]) {
    for (final scale in [1, 2, 3]) {
      testWidgets('$want sharp stroke(s) inside the page: $a @${scale}x', (
        t,
      ) async {
        final (bytes, w) = await draw(t, a, 22 * scale);
        final x = (w * x24 / 24).floor();
        var runs = 0;
        var inRun = false;
        for (var y = (w * 10 / 24).floor(); y < (w * 19.5 / 24).ceil(); y++) {
          final on = bytes.getUint8((y * w + x) * 4 + 3) >= 128;
          if (on && !inRun) runs++;
          inRun = on;
        }
        expect(runs, want, reason: '$a @${scale}x');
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

  // Owner 2026-12-09 (tab-icons-final-4): the tab bar's wallet is the same
  // drawing 1.07x bigger, same line weight, nothing clipped.
  for (final (old, tab) in [
    (AppAssets.solarWallet, AppAssets.solarWalletTab),
    (AppAssets.solarWalletSelected, AppAssets.solarWalletTabSelected),
  ]) {
    testWidgets('$tab = $old x1.07, same weight, not clipped', (t) async {
      const size = 240;
      Future<(Rect, int)> measure(String a) async {
        final (bytes, w) = await draw(t, a, size);
        var l = w, r = -1, top = w, b = -1, n = 0;
        for (var y = 0; y < w; y++) {
          for (var x = 0; x < w; x++) {
            if (bytes.getUint8((y * w + x) * 4 + 3) < 128) continue;
            n++;
            if (x < l) l = x;
            if (x > r) r = x;
            if (y < top) top = y;
            if (y > b) b = y;
          }
        }
        return (
          Rect.fromLTRB(l.toDouble(), top.toDouble(), r + 1.0, b + 1.0),
          n,
        );
      }

      final (o, on) = await measure(old);
      final (n, nn) = await measure(tab);
      expect(n.width / o.width, closeTo(1.07, 0.02));
      expect(n.height / o.height, closeTo(1.07, 0.02));
      expect(n.center.dx, closeTo(o.center.dx, 1.5));
      expect(n.center.dy, closeTo(o.center.dy, 1.5));
      // Same line weight: the inked area grows with the length only (about
      // 1.07x), not with the area (1.07^2 = 1.145).
      expect(nn / on, closeTo(1.07, 0.04));
      expect(n.left, greaterThan(0));
      expect(n.top, greaterThan(0));
      expect(n.right, lessThan(size));
      expect(n.bottom, lessThan(size));
    });
  }
}
