import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/widgets/lens_tab_bar.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ACTIVITY-TAB (owner 2026-12-08): Home's 3rd tab is Activity, a real tab
/// like Payment and Account: the Rides page in Home's tab layer under the
/// one bar, Activity selected, opening on Completed. New rider design (owner
/// 2027-01-02, 14-aktivitet.png): the arrow and the X stand on the tab too;
/// they go to Home (tab_back_test.dart).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    CustomGoogleMap.debugMounted.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    CustomGoogleMap.debugMounted.clear();
  });

  _swipeOrder();

  final barFinder = find.byKey(const ValueKey('home-tab-bar-surface'));
  late _Routes routes;

  Future<void> pumpHome(WidgetTester t) async {
    await t.runAsync(loadDeferredScreens);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    routes = _Routes();
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          navigatorObservers: [routes],
          home: const Home(),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    routes.clear();
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  LensTabBar bar(WidgetTester t) =>
      t.widget<LensTabBar>(find.byType(LensTabBar, skipOffstage: false));

  Finder inBar(String label) =>
      find.descendant(of: barFinder, matching: find.text(label));

  testWidgets('the bar: Home, Payment, Activity, Account; Activity selects '
      'with the activity icons', (t) async {
    await pumpHome(t);
    final e = bar(t).entries;
    expect(
      [for (final x in e) x.label],
      ['Home', 'Payment', 'Activity', 'Account'],
    );
    // Owner 2026-12-26: Home and Payment a black line, filled blue when
    // chosen. Activity and Account too (2026-12-27).
    expect(
      [for (final x in e) (x.iconAsset, x.selectedIconAsset, x.tintIcon)],
      [
        (AppAssets.tabHomeOutline, AppAssets.tabHomeFilled, true),
        (AppAssets.navCardOutline, AppAssets.navCardFilled, true),
        (AppAssets.tabClockArrowLine, AppAssets.tabClockArrowFilled, false),
        (AppAssets.tabPersonLine, AppAssets.tabPersonFilled, false),
      ],
    );
    for (final x in e) {
      expect(x.selectedIconInColor, isTrue, reason: x.label);
      expect(x.selects, isTrue, reason: x.label);
    }
    expect(inBar('Schedule'), findsNothing);
    await done(t);
  });

  testWidgets('tap Activity: Rides in the tab layer on Completed, no push, '
      'bar stays, Activity selected, the arrow and the X', (t) async {
    await pumpHome(t);
    await t.tap(inBar('Activity'));
    await t.pump();
    await frames(t, 40);
    expect(bar(t).selectedIndex, HomeTabs.activity);
    expect(routes.events, isEmpty, reason: 'no push for a tab');
    final page = find.descendant(
      of: find.byType(HomeTabLayer),
      matching: find.byType(RideHistory),
    );
    expect(page, findsOneWidget);
    expect(barFinder.hitTestable(), findsOneWidget);
    expect(
      find.descendant(of: page, matching: find.byTooltip('Back')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: page, matching: find.byTooltip('Close')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: page, matching: find.text('No completed rides yet')),
      findsOneWidget,
    );
    expect(CrashBreadcrumbs.instance.items.last.message, 'tab_activity');
    await done(t);
  });

  testWidgets('Activity -> Account -> Payment -> Home: no route; Rides gone '
      'once Home shows', (t) async {
    await pumpHome(t);
    for (final (label, index) in [
      ('Activity', 2),
      ('Account', 3),
      ('Payment', 1),
      ('Activity', 2),
    ]) {
      await t.tap(inBar(label));
      await t.pump();
      await frames(t, 30);
      expect(bar(t).selectedIndex, index, reason: label);
    }
    expect(find.byType(AccountHomePage, skipOffstage: false), findsOneWidget);
    await t.tap(inBar('Home'));
    await t.pump();
    await frames(t, 40);
    expect(bar(t).selectedIndex, HomeTabs.home);
    expect(find.byType(RideHistory, skipOffstage: false), findsNothing);
    expect(routes.events, isEmpty);
    await done(t);
  });

  // Fable 6 (behaviour): the Account picture shows only in the tab bar, on
  // Home and on every tab page, so its new blue changes nothing else.
  testWidgets('the Account picture is drawn only inside the tab bar', (
    t,
  ) async {
    await pumpHome(t);
    for (final label in ['Home', 'Payment', 'Activity', 'Account']) {
      if (label != 'Home') {
        await t.tap(inBar(label));
        await t.pump();
        await frames(t, 40);
      }
      final all = find.byWidgetPredicate(
        (w) =>
            w is AppIconAsset &&
            (w.asset == AppAssets.tabPersonLine ||
                w.asset == AppAssets.tabPersonFilled),
        skipOffstage: false,
      );
      final inside = find.descendant(
        of: find.byKey(
          const ValueKey('home-tab-bar-surface'),
          skipOffstage: false,
        ),
        matching: all,
      );
      expect(all.evaluate().length, inside.evaluate().length, reason: label);
      expect(inside.evaluate(), isNotEmpty, reason: label);
    }
    await done(t);
  });

  testWidgets('system Back on Activity goes Home', (t) async {
    await pumpHome(t);
    await t.tap(inBar('Activity'));
    await t.pump();
    await frames(t, 40);
    await moveraNavigatorKey.currentState!.maybePop();
    await t.pump();
    await frames(t, 40);
    expect(bar(t).selectedIndex, HomeTabs.home);
    expect(find.byType(Home), findsOneWidget);
    await done(t);
  });

  double sheetTop(WidgetTester t) => t
      .getRect(
        find.byKey(const ValueKey('home-sheet-surface'), skipOffstage: false),
      )
      .top;

  // Fable 2: "Book a ride" pushed from the menu pops with
  // startBookingResult and the menu's opener runs Where to
  // (_handleDestinationTap). On Activity the same flow runs.
  testWidgets('Book a ride on Activity: Home, then Where to; closing lands '
      'on Home, no Activity bubble, sheet at MIDDLE', (t) async {
    await pumpHome(t);
    final middle = sheetTop(t);
    await t.tap(inBar('Activity'));
    await t.pump();
    await frames(t, 40);
    await t.tap(find.text('Book a ride'));
    await t.pump();
    await frames(t, 60);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(find.byType(Home, skipOffstage: false), findsOneWidget);
    expect(routes.events.where((e) => e.startsWith('pop')), isEmpty);
    await moveraNavigatorKey.currentState!.maybePop();
    await t.pump();
    await frames(t, 60);
    expect(find.byType(RoutePickerPage), findsNothing);
    expect(bar(t).selectedIndex, HomeTabs.home);
    expect(find.byType(RideHistory, skipOffstage: false), findsNothing);
    expect(sheetTop(t), closeTo(middle, 0.6));
    await done(t);
  });

  // Fable 4: a notification / the menu can push Rides over Activity.
  testWidgets('Rides pushed over Activity: both live, closing it returns to '
      'Activity unchanged', (t) async {
    await pumpHome(t);
    await t.tap(inBar('Activity'));
    await t.pump();
    await frames(t, 40);
    moveraNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => rideHistoryScreen()),
    );
    await t.pump();
    await frames(t, 60);
    expect(find.byType(RideHistory, skipOffstage: false), findsNWidgets(2));
    expect(find.byTooltip('Back'), findsOneWidget, reason: 'pushed copy');
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Back'));
    await t.pump();
    await frames(t, 60);
    expect(t.takeException(), isNull);
    expect(find.byType(RideHistory), findsOneWidget);
    expect(bar(t).selectedIndex, HomeTabs.activity);
    expect(find.text('No completed rides yet'), findsOneWidget);
    await done(t);
  });
}

// Owner 2026-12-08 "Yes, add Activity": the swipe follows the bar.
void _swipeOrder() {
  test('swipe order = the bar: Home, Payment, Activity, Account', () {
    expect(HomeTabs.swipeOrder, [
      HomeTabs.home,
      HomeTabs.payment,
      HomeTabs.activity,
      HomeTabs.account,
    ]);
    expect(HomeTabs.nextOf(HomeTabs.payment), HomeTabs.activity);
    expect(HomeTabs.nextOf(HomeTabs.activity), HomeTabs.account);
    expect(HomeTabs.previousOf(HomeTabs.activity), HomeTabs.payment);
    expect(HomeTabs.previousOf(HomeTabs.account), HomeTabs.activity);
  });

  // Owner 2026-12-09 "Keep dark we fix later" (was "Blue everywhere"):
  // today's bar keeps its dark selected ink; only the system bar is blue.
  testWidgets('fallback bar: selected label stays dark ink, others grey', (
    t,
  ) async {
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          home: Row(
            children: [
              for (final active in [true, false])
                Expanded(
                  child: PremiumBottomNavItem(
                    iconAsset: AppAssets.solarActivity,
                    label: active ? 'On' : 'Off',
                    active: active,
                    onTap: () {},
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await t.pump();
    Text label(String l) => t.widget<Text>(
      find.descendant(
        of: find.byType(PremiumBottomNavItem),
        matching: find.byWidgetPredicate((w) => w is Text && w.data == l),
      ),
    );
    final on = label('On');
    final off = label('Off');
    expect(on.style!.color, MoveraTokens.ink);
    expect(off.style!.color, MoveraTokens.subtle);
  });
}

class _Routes extends NavigatorObserver {
  final List<String> events = [];
  void clear() => events.clear();
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      events.add('push ${route.settings.name}');
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      events.add('pop ${route.settings.name}');
}
