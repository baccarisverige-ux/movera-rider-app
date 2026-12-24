// The owner's condition (2026-12-24): on the six safety pages the blue goes
// behind the clock up to the very edge, also while the page is pulled down
// or scrolled; the driver sheet stands over the map and gets no blue there.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../responsive/responsive_harness.dart';
import 'safety_look_pages.dart';

const _size = Size(402, 700);

Future<List<Color>> _top(WidgetTester tester) async {
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final colors = <Color>[];
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & _size);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    for (final y in [0, 20, 58]) {
      // At the right edge: with no status bar the back arrow is at the left.
      final at = (y * image.width + 399) * 4;
      colors.add(
        Color.fromARGB(
          255,
          data.getUint8(at),
          data.getUint8(at + 1),
          data.getUint8(at + 2),
        ),
      );
    }
    image.dispose();
  });
  return colors;
}

void _expectBlue(List<Color> got, String when) {
  for (final (i, y) in [0, 20, 58].indexed) {
    final want = Color.lerp(
      RiderLook.sky,
      Colors.white,
      (y + .5) / RiderSky.page.height,
    )!;
    for (final (a, b) in [
      (got[i].r, want.r),
      (got[i].g, want.g),
      (got[i].b, want.b),
    ]) {
      expect((a - b).abs() * 255, lessThan(2), reason: '$when, y $y: $got');
    }
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void inset(WidgetTester tester, double top) {
    tester.view.padding = tester.view.viewPadding = FakeViewPadding(top: top);
    addTearDown(tester.view.reset);
  }

  for (final page in safetyPages.entries) {
    for (final top in [59.0, 0.0]) {
      testWidgets('${page.key}: blue to the top edge, inset $top', (
        tester,
      ) async {
        inset(tester, top);
        await pumpMoveraScreen(tester, page.value(), viewport: _size);
        // Not to rest: the PIN page has a wheel while it fetches the PIN.
        await tester.pump(const Duration(milliseconds: 400));
        _expectBlue(await _top(tester), 'at rest');
        final style = SystemChrome.latestStyle!;
        expect(style.statusBarIconBrightness, Brightness.dark);
        expect(style.statusBarBrightness, Brightness.light);

        final list = find.byType(ListView).first;
        final finger = await tester.startGesture(tester.getCenter(list));
        await finger.moveBy(const Offset(0, 40));
        await finger.moveBy(const Offset(0, 160));
        await tester.pump();
        _expectBlue(await _top(tester), 'pulled down');
        await finger.moveBy(const Offset(0, -500));
        await tester.pump();
        _expectBlue(await _top(tester), 'scrolled up');
        await finger.up();
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  testWidgets('the driver sheet: no blue at the top of the phone', (
    tester,
  ) async {
    inset(tester, 59);
    await pumpMoveraScreen(tester, const ArrivedOverMap(), viewport: _size);
    await tester.pumpAndSettle();
    for (final color in await _top(tester)) {
      // The dimmed map: no more blue in it than red.
      expect((color.b - color.r) * 255, lessThan(5), reason: '$color');
    }
  });
}
