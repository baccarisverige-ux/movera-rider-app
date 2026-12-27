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
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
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
    testWidgets('item 3 + 5 at $size: white top = bar top; card bottom = bar '
        'top - 12 (whole card from 812 up); outside the glass the white takes '
        'the tap and the sheet gets nothing; a drag from the bar moves the '
        'sheet', (t) async {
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
        final white = find.byKey(const ValueKey('home-bar-white'));
        final sheet = find.byKey(const ValueKey('home-sheet-surface'));
        expect(t.getRect(white).top, closeTo(barTop, 0.01));
        final card = t.getRect(find.byType(AdvanceBookingCard).first);
        if (size.height >= 812) {
          expect(card.bottom, closeTo(barTop - 12, 0.6));
        } else {
          // 375x667: the short stop (owner "Hide card on small phones").
          expect(card.top, greaterThanOrEqualTo(barTop - 12 - 0.6));
        }
        // Outside the glass (inside the old 30 pt slot): the white.
        for (final p in [
          Offset(45, barTop + 20),
          Offset(size.width - 45, barTop + 20),
        ]) {
          final hits = t.hitTestOnBinding(p).path.map((e) => e.target).toList();
          expect(hits, contains(t.renderObject(white)), reason: '$p');
          expect(hits, isNot(contains(t.renderObject(sheet))), reason: '$p');
        }
        // Inside the glass: not the white.
        final inGlass = Offset(size.width / 2, barTop + 20);
        expect(
          t.hitTestOnBinding(inGlass).path.map((e) => e.target),
          isNot(contains(t.renderObject(white))),
        );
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

/// Owner 2026-12-08 "Hide card on small phones" (Fable's conditions): by
/// fit, when the whole Plan ahead card cannot fit under the 65 % cap even
/// with the smallest picture, the down stop ends with Home/Work/Add 12 pt
/// above the bar; no card pixel shows above the bar and it takes no tap
/// there; at full it is whole and tappable.
void hideCardTests() {
  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (size, inset, glassTop, scale, short) in const [
    (Size(375, 667), 0.0, 109.35, 1.0, true),
    (Size(320, 568), 0.0, 109.35, 1.0, true),
    (Size(375, 812), 34.0, 125.61, 1.0, false),
    (Size(402, 874), 34.0, 125.61, 1.0, false),
    (Size(402, 874), 34.0, 125.61, 1.3, true),
  ]) {
    testWidgets('hide card: $size text x$scale -> '
        '${short ? 'short stop (no card)' : 'whole card'}', (t) async {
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
        final cardFinder = find.byType(AdvanceBookingCard).first;
        final card = t.getRect(cardFinder);
        final sheetTop = t
            .getRect(find.byKey(const ValueKey('home-sheet-surface')))
            .top;
        expect(sheetTop, greaterThanOrEqualTo(size.height * 0.35 - 0.6));
        if (short) {
          final chips = t.getRect(
            find.byKey(const ValueKey('home-saved-places-row')),
          );
          expect(chips.bottom, closeTo(barTop - 12, 0.6));
          // No card pixel above the content end.
          expect(card.top, greaterThanOrEqualTo(barTop - 12 - 0.6));
          // Not tappable there: a tap at the card's visible-looking spot
          // just under the content end hits no card.
          final p = Offset(size.width / 2, barTop - 6);
          final hits = t.hitTestOnBinding(p).path.map((e) => e.target);
          expect(hits, isNot(contains(t.renderObject(cardFinder))));
        } else {
          expect(card.bottom, closeTo(barTop - 12, 0.6));
        }
        // At full the card is whole and on screen.
        await t.tap(find.bySemanticsLabel('Toggle home panel').first);
        await frames(t, 15);
        final full = t.getRect(cardFinder);
        expect(full.top, greaterThan(0));
        expect(full.bottom, lessThanOrEqualTo(barTop - 12 + 0.6));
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
/// must not wash out the bottom edge of the Home/Work/Add pills.
void fadeTests() {
  testWidgets('short stop 375x667: the pill is as opaque at its bottom as '
      'at its top (no fade over the pills)', (t) async {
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
      final pill = t.getRect(find.text('Set Home').first);
      final row = t.getRect(
        find.byKey(const ValueKey('home-saved-places-row')),
      );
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

      // Owner 2026-12-27: the box is one flat grey with a thin line, which
      // is left out here with the corner (it would hide a fade). Darkest pixel left of its words, in its middle and near its
      // bottom edge: a fade over it would make the bottom paler.
      int darkest(int y0, int y1) {
        var best = 255 * 3;
        for (var y = y0; y <= y1; y++) {
          for (var x = row.left.round() + 14; x < pill.left.round(); x++) {
            final l = luma(x, y);
            if (l < best) best = l;
          }
        }
        return best;
      }

      final top = darkest(
        row.center.dy.round() + 14,
        row.center.dy.round() + 16,
      );
      final box = t.getRect(find.byKey(const ValueKey('home-places-box')));
      final bottom = darkest(box.bottom.floor() - 4, box.bottom.floor() - 2);
      // ignore: avoid_print
      print('FADE pill luma top $top bottom $bottom');
      // The places box: the cards' grey, 248 248 251 (T12).
      expect(top, 0xF8 + 0xF8 + 0xFB);
      expect(bottom, inInclusiveRange(top - 2, top + 2));
      img.dispose();
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
