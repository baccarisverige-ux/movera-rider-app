import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/reservations/presentation/scheduled_category_gate.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/scheduled_rides_controller.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../book_later/hold_schedule_clock.dart';

/// Owner 2026-11-18 (saved-places design, step 9): the categories screen
/// opens in two parts on EVERY way in: its header slides down from above
/// the screen while the car sheet rises from the bottom; Back reverses it.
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

  const screen = Size(390, 844);

  Future<void> frames(WidgetTester tester, int count, {int ms = 100}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(finder, findsWidgets);
  }

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: screen,
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: home),
      ),
    );
    await frames(tester, 8);
  }

  Future<void> tearDownApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  double shiftOf(WidgetTester tester, String key) => tester
      .widget<Transform>(find.byKey(ValueKey(key)))
      .transform
      .getTranslation()
      .y;

  /// Waits in small steps for the categories route, so its first frames are
  /// seen.
  Future<void> waitForCategories(WidgetTester tester) async {
    final f = find.byType(SelectRide, skipOffstage: false);
    for (var i = 0; i < 2000 && f.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 4));
    }
    expect(f, findsOneWidget);
  }

  /// The split route, its first frames, the open state and Back reversed.
  Future<void> expectSplitOpenAndBack(WidgetTester tester) async {
    final route = ModalRoute.of(
      tester.element(find.byType(SelectRide, skipOffstage: false)),
    );
    expect(route, isA<CategoriesSplitTransition<dynamic>>());
    await tester.pump();
    final header0 = shiftOf(tester, 'categories-split-header');
    final sheet0 = shiftOf(tester, 'categories-split-sheet');
    final footer0 = shiftOf(tester, 'categories-split-footer');
    expect(header0, lessThan(-60), reason: 'header starts above the top');
    expect(sheet0, greaterThan(screen.height * 0.6), reason: 'sheet below');
    expect(footer0, greaterThan(screen.height * 0.6), reason: 'footer below');
    await tester.pump(const Duration(milliseconds: 120));
    expect(shiftOf(tester, 'categories-split-header'), greaterThan(header0));
    expect(shiftOf(tester, 'categories-split-sheet'), lessThan(sheet0));
    await frames(tester, 4);
    expect(shiftOf(tester, 'categories-split-header'), closeTo(0, 0.5));
    expect(shiftOf(tester, 'categories-split-sheet'), closeTo(0, 0.5));
    // Back: the same two parts in reverse.
    route!.navigator!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      shiftOf(tester, 'categories-split-header'),
      lessThan(-10),
      reason: 'header going back up',
    );
    expect(
      shiftOf(tester, 'categories-split-sheet'),
      greaterThan(50),
      reason: 'sheet going back down',
    );
    // Matrix 2026-12-15: the backdrop fades on the way back (no empty
    // screen while header and sheet slide away).
    final fade = tester
        .widgetList<Opacity>(
          find.ancestor(
            of: find.byType(SelectRide, skipOffstage: false),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity)
        .where((v) => v < 1)
        .toList();
    expect(fade, isNotEmpty, reason: 'the categories fade on Back');
    expect(fade.first, greaterThan(0));
    // The reverse is seen, not hidden: the categories still paint on top;
    // Matrix 2026-12-15: Plan your ride waits BEHIND them (no Home flash).
    final categoriesBox = find.byType(SelectRide, skipOffstage: false);
    expect(categoriesBox, findsOneWidget);
    final behind = find.byType(RoutePickerPage, skipOffstage: false);
    if (behind.evaluate().isNotEmpty) {
      final overlay = tester.element(find.byType(Overlay).first);
      int depth(Element e) {
        var n = 0;
        e.visitAncestorElements((a) {
          n++;
          return a != overlay;
        });
        return n;
      }

      // Paint order: the categories' overlay entry comes after the picker's.
      final entries = find
          .descendant(
            of: find.byType(Overlay).first,
            matching: find.byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_OverlayEntryWidget',
            ),
          )
          .evaluate()
          .toList();
      int indexOf(Element e) => entries.indexWhere(
        (entry) => find
            .descendant(
              of: find.byElementPredicate((x) => x == entry),
              matching: find.byElementPredicate((x) => x == e),
            )
            .evaluate()
            .isNotEmpty,
      );
      expect(depth(behind.evaluate().first), greaterThan(0));
      expect(
        indexOf(behind.evaluate().first),
        lessThan(indexOf(categoriesBox.evaluate().first)),
        reason: 'Plan your ride is behind the categories, not over them',
      );
    }
    await frames(tester, 6);
    expect(find.byType(SelectRide), findsNothing);
  }

  Future<void> searchTo(WidgetTester tester) async {
    for (
      var i = 0;
      i < 40 && find.byType(TextField).evaluate().length < 2;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 450));
    await tester.enterText(find.byType(TextField).at(0), 'Stockholm Central');
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), 'Arlanda');
    await tester.pump();
    final pick = find.textContaining(
      'Stockholm Arlanda Airport',
      findRichText: true,
    );
    await waitFor(tester, pick);
    await tester.tap(pick.first);
    // AIRPORT-TERMINAL: Arlanda is an enabled airport in the demo (since
    // its list is read at /api/v1/rider/airports): the terminal is picked
    // first, then the categories open.
    await waitFor(tester, find.byType(AirportTerminalPage));
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await tester.pump();
  }

  testWidgets('after the Where to search: two-part open, Back reverses', (
    tester,
  ) async {
    await pumpApp(tester, const Home());
    await tester.tap(find.text('Where to?'));
    await searchTo(tester);
    await waitForCategories(tester);
    await expectSplitOpenAndBack(tester);
    await tearDownApp(tester);
  });

  testWidgets('after Later (Senare): the same two-part open and Back', (
    tester,
  ) async {
    // 3B (ANSWERS 21:59): Continue on the date page, not on the real clock.
    holdScheduleClock();
    await pumpApp(tester, const Home());
    await tester.tap(find.byKey(const ValueKey('home-schedule-later')));
    await searchTo(tester);
    await waitFor(tester, find.byType(ScheduleDateTimeSelector));
    await tester.tap(find.text('Continue'));
    await waitForCategories(tester);
    await expectSplitOpenAndBack(tester);
    await tearDownApp(tester);
  });

  testWidgets('the scheduled gate (Plan your ride) uses the same split', (
    tester,
  ) async {
    final session = ScheduledRideSession()
      ..pickup = 'Stockholm Central'
      ..pickupLat = 59.3303
      ..pickupLng = 18.0586
      ..dropoff = 'Stockholm Arlanda Airport'
      ..scheduledAt = DateTime.now().add(const Duration(days: 1));
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  openScheduledCategorySelector(context, session: session),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await waitForCategories(tester);
    await expectSplitOpenAndBack(tester);
    // Reopen: plays again from the start.
    await tester.tap(find.text('open'));
    await waitForCategories(tester);
    await expectSplitOpenAndBack(tester);
    await tearDownApp(tester);
  });

  testWidgets('Plan a return ride (Your ride is scheduled): same split', (
    tester,
  ) async {
    final c = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv_split',
      ),
    );
    final at = DateTime.now().add(const Duration(days: 2));
    await c.create(
      ReservationDraft(
        scheduledPickupAt: at,
        estimatedDropoffAt: at.add(const Duration(minutes: 30)),
        pickup: const ReservationPlace(
          label: 'Stockholm Central',
          lat: 59.3303,
          lng: 18.0586,
        ),
        destination: const ReservationPlace(
          label: 'Stockholm Arlanda Airport',
          lat: 59.6498,
          lng: 17.9238,
        ),
        categoryId: 'economy',
        categoryName: 'Movera',
        categoryImage: 'assets/images/rides/movera.webp',
        price: 522,
        paymentMethod: 'Cash',
      ),
    );
    await pumpApp(
      tester,
      RideScheduledPage(reservationId: 'rsv_split', controller: c),
    );
    final row = find.text('Plan a return ride');
    await tester.scrollUntilVisible(row, 400);
    await tester.tap(row);
    await waitForCategories(tester);
    await expectSplitOpenAndBack(tester);
    await tearDownApp(tester);
  });

  testWidgets('reduced motion: no movement', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => pushCategories<void>(
              context,
              SelectRide(
                pickupAddress: 'A',
                destinationAddress: 'B',
                pickupPosition: const LatLng(59.33, 18.06),
                destinationPosition: const LatLng(59.65, 17.92),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    final split = tester.widget<CategoriesSplit>(find.byType(CategoriesSplit));
    expect(split.animation.value, 1, reason: 'already in place, no movement');
    await tearDownApp(tester);
  });

  testWidgets('unwinding the ride stack to Home: categories go at once', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const Text('home')),
    );
    unawaited(
      pushCategories<void>(
        nav.currentContext!,
        const ColoredBox(color: Colors.white, child: Text('categories')),
      ),
    );
    await frames(tester, 5);
    unawaited(
      nav.currentState!.push(
        RideStageTransition<void>(const ColoredBox(color: Colors.white)),
      ),
    );
    await frames(tester, 5);
    nav.currentState!.popUntil((r) => r.isFirst);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('categories'), findsNothing, reason: 'no flash');
    expect(find.text('home'), findsOneWidget);
  });
  // The guard that every way in uses pushCategories lives in
  // tool/check_categories_entry.py (run by tool/tests in CI).
}
