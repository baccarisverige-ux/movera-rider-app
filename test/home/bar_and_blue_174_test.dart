import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_edge.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_glass_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Owner 2026-12-26, rider Home: the bar about 13 pt lower but never in the
/// phone's own bottom line area, a little bigger and more see-through; the
/// sheet's blue lighter, on Home only. Our own bar and Home's sheet since
/// 2027-01-02 as in the new rider design.
void main() {
  Future<void> scale(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(builder: (_, __) => const SizedBox()),
    );
  }

  // The bars' gap from the screen's bottom: before, Apple's now, ours now.
  for (final (size, inset, before, apple, own) in const [
    (Size(375, 667), 0.0, 26.35, 13.35, 23.32),
    (Size(402, 874), 34.0, 42.61, 29.61, 51.0),
    (Size(440, 956), 34.0, 43.42, 30.42, 52.61),
  ]) {
    testWidgets('Apple\'s bar stands 13 lower, ours never in the indicator\'s '
        'area, at $size', (t) async {
      await scale(t, size);
      expect(HomeSheetScroll.appleBarGap(inset), closeTo(apple, .01));
      expect(HomeSheetScroll.appleBarGap(inset), closeTo(before - 13, .01));
      expect(HomeSheetScroll.barGap(inset), closeTo(own, .01));
      expect(HomeSheetScroll.barGap(inset), greaterThanOrEqualTo(inset));
      // Apple's glass is the top 62 of its 83 pt frame (measured on the
      // simulator): it stays clear of the area too.
      expect(apple + 83 - 62, greaterThan(inset));
      // The content still ends 12 pt above the bar.
      expect(
        HomeSheetScroll.contentEndFromBottom(inset),
        closeTo(own + 62 * size.width / 402 + 12, .01),
      );
    });
  }

  test('sizes: Apple\'s bar and its icons as they were', () {
    expect(NativeGlassTabBar.iconPixels / 66, closeTo(1.07, .01));
    expect(NativeGlassTabBar.uiTabBarHeight, 83);
  });

  test('our bar is the design\'s glass: half white, a grey bubble', () {
    expect(HomeGlassBar.fill.a, closeTo(.5, .005));
    expect(HomeGlassBar.bubble.a, closeTo(.12, .005));
  });

  test('Home\'s sheet is white, with straight corners; every other sheet '
      'keeps its blue', () {
    for (final toFull in [0.0, .5, 1.0]) {
      final d = HomeSheetEdge.decorationFor(toFull);
      expect(d.color, Colors.white);
      expect(d.gradient, isNull);
      expect(d.borderRadius, isNull);
    }
    expect(RiderSky.sheet.colors, const [
      Color(0xFFFCFDFF),
      Color(0xFFFCFEFF),
      Colors.white,
    ]);
  });

  // Owner 2026-12-27 (APPROVED-home-2): no light blue behind the pin.
  testWidgets('the places button: the light grey of the boxes, the same '
      'when open; the shared blue stays', (t) async {
    Future<Color?> chip({required bool open}) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PremiumTopActions(
              onMenuTap: () {},
              onPlacesTap: () {},
              placesOpen: open,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final box = t.widget<AnimatedContainer>(find.byType(AnimatedContainer));
      return (box.decoration! as BoxDecoration).color;
    }

    void same(Color? got, Color want) {
      expect(got!.r, closeTo(want.r, .003));
      expect(got.g, closeTo(want.g, .003));
      expect(got.b, closeTo(want.b, .003));
    }

    same(await chip(open: false), const Color(0xFFF3F4F6));
    // 15-sparade-platser.png (owner 2027-01-02): no darker when open.
    same(await chip(open: true), const Color(0xFFF3F4F6));
    expect(RiderLook.blueFill, const Color(0xFFE3F0FE));
  });
}
