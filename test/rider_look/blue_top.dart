// The owner's condition (2026-12-24): the blue of a page goes behind the
// clock up to the very edge, also while it is pulled down or scrolled.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

import '../responsive/responsive_harness.dart';

const blueTopSize = Size(402, 700);

Future<List<Color>> topColors(WidgetTester tester) async {
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final colors = <Color>[];
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & blueTopSize);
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

/// [fixed]: the top of the Account style, this high.
void expectBlue(List<Color> got, String when, {double? fixed}) {
  for (final (i, y) in [0, 20, 58].indexed) {
    final want = Color.lerp(
      RiderLook.sky,
      fixed == null ? Colors.white : RiderLook.fixedSkyEnd,
      (y + .5) / (fixed ?? RiderSky.page.height),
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

void topInset(WidgetTester tester, double top) {
  tester.view.padding = tester.view.viewPadding = FakeViewPadding(top: top);
  addTearDown(tester.view.reset);
}

/// [fixedTop]: the pages in the Account style.
void blueTopTests(
  Map<String, Widget Function()> pages, {
  Set<String> fixedTop = const {},
}) {
  for (final page in pages.entries) {
    for (final top in [59.0, 0.0]) {
      testWidgets('${page.key}: blue to the top edge, inset $top', (
        tester,
      ) async {
        topInset(tester, top);
        final fixed = fixedTop.contains(page.key)
            ? top + RiderFixedTopPage.height
            : null;
        await pumpMoveraScreen(tester, page.value(), viewport: blueTopSize);
        // Not to rest: the PIN page has a wheel while it fetches the PIN.
        await tester.pump(const Duration(milliseconds: 400));
        expectBlue(await topColors(tester), 'at rest', fixed: fixed);
        final style = SystemChrome.latestStyle!;
        expect(style.statusBarIconBrightness, Brightness.dark);
        expect(style.statusBarBrightness, Brightness.light);

        final list = find.byType(Scrollable).first;
        final finger = await tester.startGesture(tester.getCenter(list));
        await finger.moveBy(const Offset(0, 40));
        await finger.moveBy(const Offset(0, 160));
        await tester.pump();
        expectBlue(await topColors(tester), 'pulled down', fixed: fixed);
        await finger.moveBy(const Offset(0, -500));
        await tester.pump();
        expectBlue(await topColors(tester), 'scrolled up', fixed: fixed);
        await finger.up();
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
