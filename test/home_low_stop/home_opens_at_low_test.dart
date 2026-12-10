// Owner 2026-12-10 ("make the home page sheet like down by default"): Home
// opens with its sheet at the LOW stop; dragging is unchanged.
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
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // The app's default (test/flutter_test_config.dart turns it off for the
    // tests written for the down stop).
    Home.opensAtLow = true;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    AppScope.instance.promotion.value = null;
    Home.opensAtLow = false;
  });

  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final whereCard = find.descendant(
    of: sheet,
    matching: find.byType(WhereToCard),
  );
  const size = Size(402, 874);
  const bottom = 34.0;

  Future<void> pumpHome(WidgetTester t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: bottom);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: bottom);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  }

  double barTop() => size.height - HomeSheetScroll.barTopFromBottom(bottom);

  test('the app opens Home at LOW by default', () {
    expect(Home.opensAtLowDefault, isTrue);
  });

  testWidgets('Home opens at LOW: "Where to?" sits 12 pt above the bar', (
    t,
  ) async {
    await pumpHome(t);
    expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
    final lowTop = t.getRect(sheet).top;
    // Dragging up works as before: one fling up leaves LOW for a higher stop.
    final r = t.getRect(sheet);
    await t.flingFrom(
      Offset(r.left + 30, r.top + 12),
      const Offset(0, -80),
      2000,
    );
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getRect(sheet).top, lessThan(lowTop - 50));
    await unmount(t);
  });

  testWidgets('off: Home opens at the down stop, as before', (t) async {
    Home.opensAtLow = false;
    await pumpHome(t);
    expect(t.getRect(whereCard).bottom, lessThan(barTop() - 60));
    await unmount(t);
  });
}
