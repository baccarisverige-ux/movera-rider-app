import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-04 (TestFlight 51): "When I click Schedule (Förboka) the
/// TAB BAR DISAPPEARS!" The floating tab bar stays on the Payment and
/// Account pages, with that tab selected, and the page content ends above
/// it. Owner correction 2026-12-04: NOT on the Schedule (Förboka) page.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });

  Future<void> frames(WidgetTester tester, int count, {int ms = 100}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(tester, 8);
  }

  Future<void> tearDownHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  /// The bar on top of everything (the one the rider sees).
  LiquidGlassNavRow topBar(WidgetTester tester) {
    final rows = find.byType(LiquidGlassNavRow);
    return tester.widgetList<LiquidGlassNavRow>(rows).last;
  }

  for (final (label, index) in [('Payment', 1), ('Account', 3)]) {
    testWidgets('tap $label: its page keeps the tab bar, $label selected', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.tap(find.text(label).last);
      await tester.pump();
      await frames(tester, 12);
      expect(
        find.byType(RiderTabBarPage),
        findsOneWidget,
        reason: 'the $label page keeps the tab bar',
      );
      expect(topBar(tester).selectedIndex, index);
      final bar = tester.getRect(
        find.byKey(const ValueKey('rider-tab-page-bar')),
      );
      expect(bar.bottom, lessThanOrEqualTo(844));
      // Nothing behind or under the bar: the page ends above it.
      final contentEnd = tester.getRect(
        find.byKey(const ValueKey('rider-tab-page-content-end')),
      );
      expect(contentEnd.bottom, lessThanOrEqualTo(bar.top + 1));
      // Still selected after the lens has settled (it does not glide back).
      await frames(tester, 15);
      expect(topBar(tester).selectedIndex, index);
      await tearDownHome(tester);
    });
  }

  testWidgets('the bar on a tab page reports the tapped tab', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: RiderTabBarPage(
            tab: 2,
            onTab: tapped.add,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Account'));
    await tester.pump();
    expect(tapped, [3]);
    await tester.tap(find.text('Schedule'));
    await tester.pump(LiquidGlassNavRow.actionDelayMax);
    expect(tapped, [3], reason: 'the selected tab does nothing');
    await tester.pumpAndSettle();
  });

  // Owner 2026-12-04 (device): hold the glass ~300 ms, slide slowly to a
  // tab, lift -> that tab's page opens, exactly like a tap.
  for (final (label, index) in [('Payment', 1), ('Account', 3)]) {
    testWidgets('hold, slow slide to $label and lift opens $label on Home', (
      tester,
    ) async {
      await pumpHome(tester);
      final from = tester.getCenter(find.text('Home').last);
      final to = tester.getCenter(find.text(label).last);
      final gesture = await tester.startGesture(from);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      const steps = 40;
      for (var i = 1; i <= steps; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / steps)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pump();
      await frames(tester, 12);
      expect(
        find.byType(RiderTabBarPage),
        findsOneWidget,
        reason: 'lifting the glass on $label opens its page',
      );
      expect(topBar(tester).selectedIndex, index);
      await tearDownHome(tester);
    });
  }

  // Owner correction 2026-12-04: the Schedule (Förboka) page has no tab bar.
  testWidgets('tap Schedule: the Schedule page opens without the tab bar', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.text('Schedule').last);
    await tester.pump();
    await frames(tester, 12);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(find.byType(RiderTabBarPage), findsNothing);
    await tearDownHome(tester);
  });

  // Fable step 2: Schedule with Book later switched off says so at once
  // (same notice as before) and the glass does not move or open anything.
  testWidgets('tap Schedule with Book later off: notice, nothing opens', (
    tester,
  ) async {
    Home.debugBookLaterAvailable = false;
    addTearDown(() => Home.debugBookLaterAvailable = null);
    await pumpHome(tester);
    final row = find.byType(LiquidGlassNavRow).last;
    await tester.tap(find.text('Schedule').last);
    await tester.pump();
    expect(
      find.text(
        "Booking for later isn't available yet, so nothing was booked.",
      ),
      findsOneWidget,
    );
    expect(
      tester.state<LiquidGlassNavRowState>(row).pending,
      isNull,
      reason: 'the glass does not head to Schedule',
    );
    await frames(tester, 12);
    expect(tester.state<LiquidGlassNavRowState>(row).position, 0);
    expect(find.byType(RoutePickerPage), findsNothing);
    await tearDownHome(tester);
  });
}
