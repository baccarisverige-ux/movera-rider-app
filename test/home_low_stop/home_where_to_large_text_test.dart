import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// Row L-WHERE-TO-LARGE-TEXT, the Home sheet (ANSWERS-E 22:33, choice a):
/// at large text the "Where to?" box grows with its words; at the stop
/// Home opens on, and at the low stop after a flick down, the whole box
/// stands above the tab bar (its bottom at most at the content end, bar
/// top - 12). With the real fonts, in English, Swedish and French.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    FindingDriverController.active = null;
    AppScope.instance.promotion.value = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    NativeGlassTabBar.barTop.value = null;
    Home.debugBookLaterAvailable = null;
  });

  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final whereCard = find.descendant(
    of: sheet,
    matching: find.byType(WhereToCard),
  );

  Future<void> frames(WidgetTester t, int n, {int ms = 16}) async {
    for (var i = 0; i < n; i++) {
      await t.pump(Duration(milliseconds: ms));
    }
  }

  for (final (size, inset) in const [
    (Size(320, 568), 0.0),
    (Size(375, 667), 0.0),
    (Size(393, 852), 34.0),
  ]) {
    for (final lang in const ['en', 'sv', 'fr']) {
      for (final text in const [2.0, 3.12]) {
        testWidgets('$size $lang text $text: the grown Where to box stands '
            'above the tab bar, at the opening stop and at LOW', (t) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          t.view
            ..physicalSize = size
            ..devicePixelRatio = 1
            ..padding = FakeViewPadding(top: inset > 0 ? 59 : 20, bottom: inset)
            ..viewPadding = FakeViewPadding(
              top: inset > 0 ? 59 : 20,
              bottom: inset,
            );
          t.platformDispatcher.textScaleFactorTestValue = text;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearAllTestValues);
          L10n.use(lang);
          addTearDown(() => L10n.use('en'));
          Home.debugBookLaterAvailable = true;
          await t.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, _) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                home: const Home(),
              ),
            ),
          );
          await frames(t, 10, ms: 100);
          final contentEnd =
              size.height - HomeSheetScroll.barTopFromBottom(inset) - 12;
          expect(
            t.getRect(whereCard).bottom,
            lessThanOrEqualTo(contentEnd + 0.6),
            reason: 'opening stop',
          );
          final grab = t.getRect(sheet).topLeft + const Offset(30, 12);
          await t.flingFrom(grab, const Offset(0, 80), 2000);
          await frames(t, 40);
          expect(
            t.getRect(whereCard).bottom,
            lessThanOrEqualTo(contentEnd + 0.6),
            reason: 'after a flick down',
          );
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump(const Duration(seconds: 30));
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
