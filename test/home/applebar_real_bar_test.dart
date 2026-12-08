import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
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
