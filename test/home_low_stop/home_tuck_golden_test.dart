import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// HOME-LOW-STOP-TUCK goldens (Fable PLAN OK 5: new names, never
/// home_rest_*_low.png): the LOW stop on 320x568, 390x844, 402x874 and
/// Android 360x800, without a promotion (the owner's picture: grab line +
/// Where to + bar) and, once, with one (the row above Where to).
void main() {
  // HOME-RECENT: this file pins today's Home (the journey sections below
  // Plan ahead), so it runs with the Recent flag off.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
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
  tearDown(() => AppScope.instance.promotion.value = null);

  final shot = GlobalKey();
  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final whereCard = find.descendant(
    of: sheet,
    matching: find.byType(WhereToCard),
  );

  for (final (name, size, top, bottom, android, promo) in const [
    ('320x568', Size(320, 568), 0.0, 0.0, false, false),
    ('390x844', Size(390, 844), 47.0, 34.0, false, false),
    ('402x874', Size(402, 874), 62.0, 34.0, false, false),
    ('android_360x800', Size(360, 800), 0.0, 0.0, true, false),
    ('390x844', Size(390, 844), 47.0, 34.0, false, true),
  ]) {
    final file = 'home_tuck_${name}_low${promo ? '_promo' : ''}.png';
    testWidgets('LOW golden $file', (t) async {
      debugDefaultTargetPlatformOverride = android
          ? TargetPlatform.android
          : TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(top: top, bottom: bottom);
      t.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
      addTearDown(t.view.reset);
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
        Future<void> frames(int n) async {
          for (var i = 0; i < n; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await frames(10);
        AppScope.instance.promotion.value = promo
            ? const RiderPromotion(
                id: 'promo_golden',
                title: 'Golden promotion',
                percentOff: 30,
                ridesLeft: 2,
                ridesTotal: 3,
              )
            : null;
        await frames(10);
        final r = t.getRect(sheet);
        await t.flingFrom(
          Offset(r.left + 30, r.top + 12),
          const Offset(0, 80),
          2000,
        );
        await frames(15);
        final barTop = size.height - HomeSheetScroll.barTopFromBottom(bottom);
        expect(
          t.getRect(whereCard).bottom,
          closeTo(barTop - HomeDesign.s(HomeSheetGap.overBar), 0.6),
        );
        await expectLater(find.byKey(shot), matchesGoldenFile('goldens/$file'));
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 30));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
