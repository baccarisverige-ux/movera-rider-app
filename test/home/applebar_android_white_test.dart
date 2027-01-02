import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable item 6: an Android picture of the white below today's bar (owner
/// "Yes, same for all"), at the down stop, for the owner.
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

  final shot = GlobalKey();
  for (final (name, size, bottom) in const [
    ('393x852', Size(393, 852), 24.0),
    ('360x800', Size(360, 800), 0.0),
  ]) {
    testWidgets('Android $name: the page runs on behind the glass '
        'bar to the screen\'s end, full width', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: bottom);
      t.view.viewPadding = FakeViewPadding(bottom: bottom);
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
        for (var i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        AppScope.instance.promotion.value = null;
        for (var i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        // New rider design (before: a white band from the bar top down).
        expect(find.byKey(const ValueKey('home-bar-white')), findsNothing);
        final page = t.getRect(
          find.byKey(const ValueKey('home-sheet-content-clip')),
        );
        final bar = t.getRect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
        );
        expect(
          bar.top,
          closeTo(size.height - HomeSheetScroll.barTopFromBottom(bottom), 0.01),
        );
        expect(page.width, size.width);
        expect(page.bottom, greaterThanOrEqualTo(size.height));
        await expectLater(
          find.byKey(shot),
          matchesGoldenFile('goldens/applebar_android_white_$name.png'),
        );
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
