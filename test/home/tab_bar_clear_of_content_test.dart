import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-03: "The content inside the sheet must show only above the
/// tab bar". With the sheet down, the whole "Where to?" card stays above the
/// content fade and clear of the floating pill, on every phone, with or
/// without a bottom inset; the pill sits 31 pt above the bottom as on main.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // The old promotion row on Home's sheet (off in the app since the
    // promotion tab, owner 2026-12-11; kept behind HomePromotionRow).
    HomePromotionRow.enabled = true;
    addTearDown(() => HomePromotionRow.enabled = false);
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  const phones = <(Size, double)>[
    (Size(390, 844), 0),
    (Size(390, 844), 34),
    (Size(393, 852), 34),
    (Size(375, 667), 0),
    (Size(360, 800), 24),
    (Size(360, 640), 48),
  ];
  for (final (size, inset) in phones) {
    testWidgets('middle stop: the saved-place chips are fully above the fade '
        'at $size inset $inset', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(bottom: inset);
      tester.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(tester.view.reset);
      try {
        await tester.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.bySemanticsLabel('Toggle home panel').first);
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final clip = tester.renderObject<RenderClipRect>(
          find.byKey(const ValueKey('home-sheet-content-clip')),
        );
        final end = clip
            .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
            .dy;
        final fadeStart = end - HomeSheetScroll.fade * ResSize.h;
        final chip = tester.getRect(find.text('Set Home').first);
        expect(
          chip.bottom,
          lessThanOrEqualTo(fadeStart + 0.01),
          reason: 'chip $chip fade starts $fadeStart',
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('scroll padding at a 34 pt inset clears the pill and the fade', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, __) => const SizedBox()),
    );
    // Viewport bottom is the inset; the content must end at the fade start.
    final need =
        HomeSheetScroll.contentEndFromBottom(34) +
        HomeSheetScroll.fade * ResSize.h -
        34;
    expect(HomeSheetScroll.navClearance(34), greaterThanOrEqualTo(need - 0.01));
    expect(HomeSheetScroll.barGap(34), closeTo(34, 0.01));
  });

  // Home sheet v3e step 2: with the shorter low stop too, with and
  // without the promotion row.
  for (final promotion in [false, true]) {
    for (final (size, inset) in phones) {
      testWidgets('sheet down: Where to? is fully above the fade at $size '
          'inset $inset${promotion ? ' with a promotion' : ''}', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = FakeViewPadding(bottom: inset);
        tester.view.viewPadding = FakeViewPadding(bottom: inset);
        addTearDown(tester.view.reset);
        try {
          await tester.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, __) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                home: const Home(),
              ),
            ),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (promotion) {
            AppScope.instance.promotion.value = const RiderPromotion(
              id: 'promo-1',
              title: 'Welcome',
              percentOff: 20,
              ridesLeft: 3,
              ridesTotal: 3,
            );
            for (var i = 0; i < 15; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
          final clip = tester.renderObject<RenderClipRect>(
            find.byKey(const ValueKey('home-sheet-content-clip')),
          );
          final end = clip
              .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
              .dy;
          final fadeStart = end - HomeSheetScroll.fade * ResSize.h;
          if (promotion) {
            final row = tester.getRect(find.byType(PromotionTicket).first);
            expect(row.bottom, lessThanOrEqualTo(fadeStart + 0.01));
          }
          final card = tester.getRect(
            find.byKey(const ValueKey('home-where-to')),
          );
          final bar = tester.getRect(
            find.byKey(const ValueKey('home-tab-bar-surface')),
          );
          expect(
            card.bottom,
            lessThanOrEqualTo(fadeStart + 0.01),
            reason: 'card $card fade starts $fadeStart',
          );
          expect(end, lessThanOrEqualTo(bar.top + 0.01));
          // Owner 2026-12-26: 13 pt lower than main's place (31 pt, or 8 pt
          // above the home indicator), never in the indicator's area.
          expect(
            size.height - bar.bottom,
            closeTo(
              math.max(
                math.max(31 * ResSize.h, inset + 8 * ResSize.h) - 13,
                inset,
              ),
              0.05,
            ),
          );
          // The card takes its taps everywhere (not cut by the clip).
          final hits = tester
              .hitTestOnBinding(Offset(card.center.dx, card.bottom - 3))
              .path
              .map((e) => e.target);
          expect(
            hits.contains(
              tester.renderObject(find.byKey(const ValueKey('home-where-to'))),
            ),
            isTrue,
          );
        } finally {
          AppScope.instance.promotion.value = null;
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }
}
