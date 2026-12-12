// Owner 2026-12-11: the promotion tab on Home replaces the sheet's
// promotion row; with a promotion a tap opens the "Where to?" search.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _promotion = RiderPromotion(
  id: 'promo_home',
  title: '30% off your next 5 rides',
  percentOff: 30,
  ridesLeft: 4,
  ridesTotal: 5,
);

void unawaitedPush(Route<void> route) {
  moveraNavigatorKey.currentState!.push(route);
}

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

  /// Home with exactly [promotion] (the demo server's own promotion is
  /// held off).
  Future<void> pumpHome(WidgetTester t, RiderPromotion? promotion) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    // As the app opens: Home at LOW, the middle of the map clear.
    Home.opensAtLow = true;
    addTearDown(() => Home.opensAtLow = false);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(t.view.reset);
    void hold() {
      if (AppScope.instance.promotion.value != promotion) {
        AppScope.instance.promotion.value = promotion;
      }
    }

    AppScope.instance.promotion.value = promotion;
    AppScope.instance.promotion.addListener(hold);
    addTearDown(() {
      AppScope.instance.promotion.removeListener(hold);
      AppScope.instance.promotion.value = null;
    });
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

  Future<void> frames(WidgetTester t, Duration d) async {
    for (var ms = 0; ms < d.inMilliseconds; ms += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  }

  PromoTabState tab(WidgetTester t) =>
      t.state<PromoTabState>(find.byType(PromoTab));

  testWidgets('a promotion: the tab, no row on the sheet; a tap opens the '
      'search', (t) async {
    await pumpHome(t, _promotion);
    expect(find.byType(PromoTab), findsOneWidget);
    expect(find.byType(PromotionTicket), findsNothing);
    // It opened by itself once and tucked back.
    await frames(t, const Duration(milliseconds: 3600));
    expect(tab(t).maxOpenness, greaterThan(0.99));
    expect(tab(t).openness, 0);
    final box = t.getRect(find.byKey(const ValueKey('promo-tab')));
    await t.tapAt(Offset(16, box.center.dy));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Plan your ride'), findsOneWidget);
    await unmount(t);
  });

  testWidgets('no promotion: a tap opens the tab, which tucks back by '
      'itself', (t) async {
    await pumpHome(t, null);
    final box = t.getRect(find.byKey(const ValueKey('promo-tab')));
    expect(box.center.dy, closeTo(874 / 2, 60), reason: 'middle of the map');

    await t.tapAt(Offset(16, box.center.dy));
    await frames(t, const Duration(milliseconds: 800));
    expect(tab(t).openness, closeTo(1, 0.02));
    expect(find.text('No promotions right now'), findsOneWidget);
    expect(find.text('Plan your ride'), findsNothing);
    await frames(t, const Duration(milliseconds: 2800));
    expect(tab(t).openness, 0);
    await unmount(t);
  });

  test('the old sheet row is off', () {
    expect(HomePromotionRow.enabled, isFalse);
  });

  testWidgets('another screen over Home: no tab is built under it; back on '
      'Home the tab returns', (t) async {
    await pumpHome(t, _promotion);
    expect(find.byType(PromoTab), findsOneWidget);
    // A screen pushed over Home (as Set pickup, then Finding your driver).
    unawaitedPush(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('covering screen')),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('covering screen'), findsOneWidget);
    // Not merely offstage: Home builds no tab at all while covered.
    expect(find.byType(PromoTab, skipOffstage: false), findsNothing);
    expect(
      find.byKey(const ValueKey('promo-tab-hidden'), skipOffstage: false),
      findsOneWidget,
    );
    moveraNavigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(PromoTab), findsOneWidget);
    await unmount(t);
  });

  for (final status in [
    RideStatus.bookingRequested,
    RideStatus.findingDriver,
    RideStatus.driverArriving,
    RideStatus.tripInProgress,
  ]) {
    testWidgets('a ride ${status.name}: Home builds no tab', (t) async {
      AppScope.instance.ride.status = status;
      addTearDown(() => AppScope.instance.ride.status = RideStatus.idle);
      await pumpHome(t, _promotion);
      expect(find.byType(PromoTab, skipOffstage: false), findsNothing);
      AppScope.instance.ride
        ..status = RideStatus.idle
        ..rideId = null;
      await unmount(t);
    });
  }

  testWidgets('a ride that ends while Home stays on top: the tab comes back '
      'with no other trigger', (t) async {
    AppScope.instance.ride.status = RideStatus.findingDriver;
    addTearDown(() => AppScope.instance.ride.status = RideStatus.idle);
    await pumpHome(t, _promotion);
    expect(find.byType(PromoTab, skipOffstage: false), findsNothing);
    AppScope.instance.ride.status = RideStatus.idle;
    await t.pump();
    expect(find.byType(PromoTab), findsOneWidget);
    await unmount(t);
  });

  testWidgets('a ride that starts while Home stays on top: the tab goes at '
      'once', (t) async {
    await pumpHome(t, _promotion);
    expect(find.byType(PromoTab), findsOneWidget);
    AppScope.instance.ride.status = RideStatus.bookingRequested;
    addTearDown(() => AppScope.instance.ride.status = RideStatus.idle);
    await t.pump();
    expect(find.byType(PromoTab, skipOffstage: false), findsNothing);
    AppScope.instance.ride.status = RideStatus.idle;
    await unmount(t);
  });
}
