import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable step 3 (owner 2026-12-04, one still bar): Home keeps the selected
/// tab itself, and Home's own bar shows it, while the tab pages are still
/// pushed over Home (no visual change yet).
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
    // The demo promotion row loads after the first frames; the down stop
    // takes its shape from it (Fable fix 1 / owner hide-card rule).
    await frames(tester, 20);
  }

  Future<void> tearDownHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  /// Home's own bar (under any pushed page).
  int homeTab(WidgetTester tester) => tester
      .widget<LiquidGlassNavRow>(
        find.descendant(
          of: find.byKey(
            const ValueKey('home-tab-bar-surface'),
            skipOffstage: false,
          ),
          matching: find.byType(LiquidGlassNavRow, skipOffstage: false),
          skipOffstage: false,
        ),
      )
      .selectedIndex;

  /// The bar on top (the one the rider sees).
  Finder topBarText(String label) => find.text(label).last;

  for (final (label, index) in [('Payment', 1), ('Account', 3)]) {
    testWidgets('tap $label: Home\'s bar selects $label on the next frame', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.tap(topBarText(label));
      await tester.pump();
      expect(homeTab(tester), index);
      await frames(tester, 12);
      expect(homeTab(tester), index);
      await tearDownHome(tester);
    });
  }

  // ACTIVITY-TAB (owner 2026-12-08): old "tap Schedule: Home's bar stays
  // on Home" -> the 3rd tab is Activity, a real tab: the bar reports it.
  testWidgets('tap Activity: Home\'s bar reports Activity', (tester) async {
    await pumpHome(tester);
    await tester.tap(topBarText('Activity'));
    await tester.pump();
    expect(homeTab(tester), HomeTabs.activity);
    await frames(tester, 12);
    expect(homeTab(tester), HomeTabs.activity);
    await tearDownHome(tester);
  });

  testWidgets('from Payment, Account on the page bar: Home\'s bar reports '
      'Account once its page is pushed', (tester) async {
    await pumpHome(tester);
    await tester.tap(topBarText('Payment'));
    await tester.pump();
    await frames(tester, 12);
    await tester.tap(topBarText('Account'));
    await tester.pump();
    await frames(tester, 12);
    expect(_tabPage, findsOneWidget);
    expect(homeTab(tester), HomeTabs.account);
    await tearDownHome(tester);
  });

  testWidgets('closing a tab page (back) returns Home\'s bar to Home', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(topBarText('Payment'));
    await tester.pump();
    await frames(tester, 12);
    await moveraNavigatorKey.currentState!.maybePop();
    await tester.pump();
    await frames(tester, 12);
    expect(_tabPage, findsNothing);
    expect(homeTab(tester), HomeTabs.home);
    await tearDownHome(tester);
  });

  testWidgets('swipe-close from Payment returns Home\'s bar to Home', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(topBarText('Payment'));
    await tester.pump();
    await frames(tester, 12);
    await tester.fling(_tabPage, const Offset(300, 0), 1500);
    await tester.pump();
    await frames(tester, 12);
    expect(_tabPage, findsNothing);
    expect(homeTab(tester), HomeTabs.home);
    await tearDownHome(tester);
  });

  testWidgets('Android back from Account returns Home\'s bar to Home', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(topBarText('Account'));
    await tester.pump();
    await frames(tester, 12);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await frames(tester, 12);
    expect(_tabPage, findsNothing);
    expect(homeTab(tester), HomeTabs.home);
    await tearDownHome(tester);
  });

  testWidgets('tap Home on Home: stays Home, nothing pushed, the sheet goes '
      'to its low stop', (tester) async {
    await pumpHome(tester);
    double sheetTop() =>
        tester.getRect(find.byKey(const ValueKey('home-sheet-surface'))).top;
    final low = sheetTop();
    await tester.tap(find.bySemanticsLabel('Toggle home panel').first);
    await frames(tester, 15);
    expect(sheetTop(), lessThan(low - 50), reason: 'sheet at the middle stop');
    await tester.tap(topBarText('Home'));
    await tester.pump();
    expect(homeTab(tester), HomeTabs.home);
    await frames(tester, 12);
    expect(homeTab(tester), HomeTabs.home);
    expect(_tabPage, findsNothing);
    expect(sheetTop(), closeTo(low, 1), reason: 'back at the low stop');
    await tearDownHome(tester);
  });
}

/// A tab page in Home's tab layer (Payment or Account).
final _tabPage = find.byWidgetPredicate(
  (w) => w is WalletAndPaymentsScreen || w is AccountHomePage,
);
