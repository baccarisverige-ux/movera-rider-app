import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_address_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable items 3 and 5 (APPLEBAR): the real bar's numbers from the iOS 26
/// simulator (run 48015433608) set on [NativeGlassTabBar]: the glass top
/// (125.61 / 125.39 / 109.35 pt from the bottom) and a glass rect narrower
/// than the bar's slot.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(NativeGlassTabBar.debugResetFailure);

  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (size, inset, glassTop) in const [
    (Size(375, 667), 0.0, 109.35),
    (Size(375, 812), 34.0, 125.61),
    (Size(402, 874), 34.0, 125.61),
  ]) {
    testWidgets('item 3 + 5 at $size: the address card stands whole above the '
        'bar top; inside the glass no tap reaches the page; a drag from the '
        'bar moves the sheet', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(t.view.reset);
      final barTop = size.height - glassTop;
      // A glass 60 pt in from each side (narrower than the bar's slot).
      NativeGlassTabBar.glassRect.value = Rect.fromLTWH(
        60,
        barTop,
        size.width - 120,
        62,
      );
      NativeGlassTabBar.barTop.value = glassTop;
      NativeGlassTabBar.glassShown.value = true;
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        await frames(t, 12);
        final sheet = find.byKey(const ValueKey('home-sheet-surface'));
        final card = t.getRect(find.byType(HomeAddressCard));
        expect(card.bottom, closeTo(barTop - 35 * size.width / 402, 0.6));
        // New rider design: the page is seen behind the glass (before: a
        // white band). Inside the glass nothing of it is tapped; beside the
        // glass what one sees is what one taps.
        final page = t.renderObject(
          find.byKey(const ValueKey('home-sheet-content-clip')),
        );
        final inPage = <RenderObject>{};
        void visit(RenderObject o) {
          inPage.add(o);
          o.visitChildren(visit);
        }

        page.visitChildren(visit);
        for (final x in [62.0, size.width / 2, size.width - 62]) {
          for (final y in [barTop + 2, barTop + 30, barTop + 60]) {
            final hits = t
                .hitTestOnBinding(Offset(x, y))
                .path
                .map((e) => e.target);
            expect(
              hits.whereType<RenderPointerListener>().any(inPage.contains),
              isFalse,
              reason: '$x, $y',
            );
          }
        }
        final inGlass = Offset(size.width / 2, barTop + 20);
        // A drag that starts on the bar moves the sheet up.
        final before = t.getRect(sheet).top;
        await t.dragFrom(inGlass, const Offset(0, -150));
        await t.pump(const Duration(milliseconds: 16));
        expect(t.getRect(sheet).top, lessThan(before - 50));
        await frames(t, 15);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
  hideCardTests();
  lateMeasureTests();
  fadeTests();
}

/// Owner 2026-12-08 "Hide card on small phones" (Fable's conditions). In the
/// new rider design the down stop's card is the address card: it fits whole
/// above the bar on every phone and at large text; where it cannot, the
/// 65 % cap holds and the sheet still opens to the whole page.
void hideCardTests() {
  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (size, inset, glassTop, scale) in const [
    (Size(375, 667), 0.0, 109.35, 1.0),
    (Size(320, 568), 0.0, 109.35, 1.0),
    (Size(375, 812), 34.0, 125.61, 1.0),
    (Size(402, 874), 34.0, 125.61, 1.0),
    (Size(402, 874), 34.0, 125.61, 1.3),
  ]) {
    testWidgets('down stop: $size text x$scale -> whole address card', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      NativeGlassTabBar.barTop.value = glassTop;
      final barTop = size.height - glassTop;
      var opened = 0;
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
              onGenerateRoute: (_) {
                opened++;
                return null;
              },
            ),
          ),
        );
        await frames(t, 12);
        AppScope.instance.promotion.value = null;
        await frames(t, 12);
        final card = find.byType(HomeAddressCard);
        final sheetTop = t
            .getRect(find.byKey(const ValueKey('home-sheet-surface')))
            .top;
        expect(sheetTop, greaterThanOrEqualTo(size.height * 0.35 - 0.6));
        expect(
          t.getRect(card).bottom,
          closeTo(barTop - 35 * size.width / 402, 0.6),
        );
        // At full the card is whole and on screen.
        await t.tap(find.bySemanticsLabel('Toggle home panel').first);
        await frames(t, 15);
        final full = t.getRect(card);
        expect(full.top, greaterThan(0));
        expect(full.bottom, lessThanOrEqualTo(barTop - 12));
        expect(opened, 0);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

/// Fable item 7: the system bar swaps in late (its first measure comes
/// after Home is seated on today's bar). A sheet resting low re-seats with
/// no jump bigger than the bar-top difference; a sheet under a finger does
/// not move.
void lateMeasureTests() {
  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  for (final finger in [false, true]) {
    testWidgets(
      'late first measure ${finger ? 'with a finger on the sheet: '
                'it does not move under the finger' : 'at rest: re-seats by no more '
                'than the bar-top difference'}',
      (t) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        const size = Size(402, 874);
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.view.padding = const FakeViewPadding(bottom: 34);
        t.view.viewPadding = const FakeViewPadding(bottom: 34);
        addTearDown(t.view.reset);
        try {
          await t.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, __) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                home: const Home(),
              ),
            ),
          );
          await frames(t, 12);
          AppScope.instance.promotion.value = null;
          await frames(t, 12);
          final sheet = find.byKey(const ValueKey('home-sheet-surface'));
          final todayTop = HomeSheetScroll.barTopFromBottom(34);
          final before = t.getRect(sheet).top;
          TestGesture? g;
          if (finger) {
            g = await t.startGesture(Offset(size.width / 2, before + 8));
            await t.pump(const Duration(milliseconds: 16));
          }
          NativeGlassTabBar.barTop.value = 125.61;
          final diff = (125.61 - todayTop).abs();
          var worst = 0.0;
          for (var i = 0; i < 20; i++) {
            await t.pump(const Duration(milliseconds: 16));
            final d = (t.getRect(sheet).top - before).abs();
            if (d > worst) worst = d;
            if (finger) expect(d, lessThan(0.5), reason: 'frame $i');
          }
          if (finger) {
            await g!.up();
            await frames(t, 10);
          } else {
            expect(worst, lessThanOrEqualTo(diff + 0.6));
            expect(worst, greaterThan(0));
          }
          // ignore: avoid_print
          print(
            'LATE finger=$finger bar-top diff ${diff.toStringAsFixed(2)} '
            'worst move ${worst.toStringAsFixed(2)}',
          );
        } finally {
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}

/// Fable (TestFlight 48037822004): at the short stop on 375x667 the fade
/// must not wash out the bottom edge of the saved places (the address card
/// since the new rider design).
void fadeTests() {
  testWidgets('short stop 375x667: the address card is as white at its '
      'bottom as at its top, its words as dark (no fade over it)', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    const size = Size(375, 667);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    NativeGlassTabBar.barTop.value = 109.35;
    final shot = GlobalKey();
    try {
      await t.pumpWidget(
        RepaintBoundary(
          key: shot,
          child: MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        ),
      );
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      AppScope.instance.promotion.value = null;
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final boundary =
          t.renderObject(find.byKey(shot)) as RenderRepaintBoundary;
      final img = (await t.runAsync(() => boundary.toImage()))!;
      final data = (await t.runAsync(
        () => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba),
      ))!;
      int luma(int x, int y) {
        final o = (y * img.width + x) * 4;
        return data.getUint8(o) + data.getUint8(o + 1) + data.getUint8(o + 2);
      }

      final card = t.getRect(find.byType(HomeAddressCard));
      final x = (card.left + 8).round();
      final top = luma(x, card.top.round() + 8);
      final bottom = luma(x, card.bottom.round() - 8);
      expect(top, 255 * 3);
      expect(bottom, 255 * 3);
      var darkest = 255 * 3;
      final words = t.getRect(find.text('Set Home').last);
      for (var y = words.top.round(); y < words.bottom; y++) {
        for (var at = words.left.round(); at < words.right; at++) {
          darkest = math.min(darkest, luma(at, y));
        }
      }
      // HomeDesign.rowGrey as it is, not washed out.
      final grey = HomeDesign.rowGrey;
      expect(darkest, closeTo((grey.r + grey.g + grey.b) * 255, 6));
      img.dispose();
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
