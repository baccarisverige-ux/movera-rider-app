import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_glass_bar.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable step 4 (owner 2026-12-04, one still bar): Home's tab bar lives on
/// Home's root Stack, above the sheet, pixel for pixel where it was inside
/// the sheet; an upward drag from the bar still lifts the sheet.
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

  // The bar's rect, the same at every sheet position (new rider design:
  // 296 x 62 of 402, 17 over the home indicator).
  const phones = <(Size, double, double, Rect)>[
    (Size(402, 874), 62, 34, Rect.fromLTRB(53, 761, 349, 823)),
    (Size(390, 844), 0, 0, Rect.fromLTRB(51.42, 759.60, 338.58, 819.75)),
    (Size(390, 844), 0, 34, Rect.fromLTRB(51.42, 733.36, 338.58, 793.51)),
  ];

  final barFinder = find.byKey(const ValueKey('home-tab-bar-surface'));
  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double top = 0,
    double bottom = 0,
  }) async {
    // ACTIVITY-TAB: Rides is a deferred screen; load it now (a deferred
    // load does not finish inside the fake clock).
    await tester.runAsync(loadDeferredScreens);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(tester, 10);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  }

  double sheetTop(WidgetTester tester) => tester.getRect(sheetFinder).top;

  void expectRect(Rect actual, Rect want, String where) {
    for (final (a, w, n) in [
      (actual.left, want.left, 'left'),
      (actual.top, want.top, 'top'),
      (actual.right, want.right, 'right'),
      (actual.bottom, want.bottom, 'bottom'),
    ]) {
      expect(a, closeTo(w, 0.06), reason: '$where: bar $n ($actual)');
    }
  }

  Future<void> toMiddle(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Toggle home panel').first);
    await frames(tester, 15);
  }

  // Home sheet v3e step 1: one stop per drag, three drags to full.
  Future<void> toFull(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      final r = tester.getRect(sheetFinder);
      await tester.dragFrom(
        Offset(r.left + 30, r.top + 40),
        const Offset(0, -900),
      );
      await frames(tester, 15);
    }
  }

  for (final (size, top, bottom, want) in phones) {
    testWidgets('the bar stays where it was at $size insets $top/$bottom: '
        'low, middle, full and every frame of a drag', (tester) async {
      await pumpHome(tester, size: size, top: top, bottom: bottom);
      final low = sheetTop(tester);
      expectRect(tester.getRect(barFinder), want, 'low');
      final from = tester.getCenter(
        find.byKey(const ValueKey('home-where-to')),
      );
      final g = await tester.startGesture(from);
      for (var i = 0; i < 30; i++) {
        await g.moveBy(const Offset(0, -25));
        await tester.pump(const Duration(milliseconds: 16));
        expectRect(tester.getRect(barFinder), want, 'drag frame $i');
      }
      await g.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expectRect(tester.getRect(barFinder), want, 'settle frame $i');
      }
      expect(sheetTop(tester), lessThan(low - 100), reason: 'sheet rose');
      expectRect(tester.getRect(barFinder), want, 'full');
      // Home sheet v3e step 3: the grab line is not tappable at full; Home
      // on the bar lowers the sheet instead.
      await tester.tap(
        find.descendant(of: barFinder, matching: find.text('Home')),
      );
      await frames(tester, 15);
      expectRect(tester.getRect(barFinder), want, 'after Home');
      await done(tester);
    });
  }

  testWidgets('the bar is not inside the sheet', (tester) async {
    await pumpHome(tester);
    expect(barFinder, findsOneWidget);
    expect(find.descendant(of: sheetFinder, matching: barFinder), findsNothing);
    await done(tester);
  });

  // The words in the bar (Home's page has a "Payment" card too).
  Finder inBar(String label) =>
      find.descendant(of: barFinder, matching: find.text(label));

  // Condition L: a vertical drag that starts on the bar moves the sheet.
  Offset iconOf(WidgetTester tester, String label) {
    final r = tester.getRect(inBar(label));
    return Offset(r.center.dx, r.top - 12);
  }

  Offset labelOf(WidgetTester tester, String label) =>
      tester.getCenter(inBar(label));

  Offset gapOf(WidgetTester tester) {
    final p = tester.getRect(inBar('Payment'));
    final s = tester.getRect(inBar('Activity'));
    return Offset((p.right + s.left) / 2, p.center.dy);
  }

  for (final (name, at) in <(String, Offset Function(WidgetTester))>[
    ('an icon', (t) => iconOf(t, 'Payment')),
    ('a label', (t) => labelOf(t, 'Payment')),
    ('the gap between two tabs', gapOf),
  ]) {
    testWidgets('an upward drag from $name lifts the sheet', (tester) async {
      await pumpHome(tester);
      final low = sheetTop(tester);
      await tester.dragFrom(at(tester), const Offset(0, -300));
      await frames(tester, 15);
      expect(sheetTop(tester), lessThan(low - 50));
      expect(_tabPage, findsNothing);
      expect(find.byType(RoutePickerPage), findsNothing);
      await done(tester);
    });
  }

  testWidgets('a downward drag from the bar at the middle stop lowers it', (
    tester,
  ) async {
    await pumpHome(tester);
    final low = sheetTop(tester);
    await toMiddle(tester);
    final mid = sheetTop(tester);
    expect(mid, lessThan(low - 50));
    await tester.dragFrom(labelOf(tester, 'Payment'), const Offset(0, 300));
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(low, 1));
    expect(_tabPage, findsNothing);
    await done(tester);
  });

  testWidgets('sheet full: an upward drag from the bar keeps the sheet full '
      'and opens nothing', (tester) async {
    await pumpHome(tester);
    await toFull(tester);
    final full = sheetTop(tester);
    await tester.dragFrom(labelOf(tester, 'Payment'), const Offset(0, -300));
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(full, 1));
    expect(_tabPage, findsNothing);
    expect(find.byType(RoutePickerPage), findsNothing);
    await done(tester);
  });

  // No tap leaks: each tab does its own thing only.
  // ACTIVITY-TAB (owner 2026-12-08): old 'Schedule' (a booking flow) ->
  // 'Activity' (a tab page, no route picker).
  for (final label in ['Home', 'Payment', 'Activity', 'Account']) {
    testWidgets('tap $label triggers only $label', (tester) async {
      await pumpHome(tester);
      final low = sheetTop(tester);
      await tester.tap(inBar(label));
      await tester.pump();
      expect(
        tester
            .getRect(
              find.byKey(
                const ValueKey('home-sheet-surface'),
                skipOffstage: false,
              ),
            )
            .top,
        closeTo(low, 0.5),
        reason: 'the sheet does not move',
      );
      await frames(tester, 12);
      expect(
        _tabPage,
        label == 'Payment' || label == 'Activity' || label == 'Account'
            ? findsOneWidget
            : findsNothing,
      );
      expect(find.byType(RoutePickerPage), findsNothing);
      expect(find.byType(SelectRide), findsNothing, reason: 'no place used');
      await done(tester);
    });
  }

  testWidgets('a horizontal slide on the bar moves the lens and never fires '
      'the sheet\'s left swipe', (tester) async {
    await pumpHome(tester);
    final g = await tester.startGesture(labelOf(tester, 'Account'));
    final state = tester.state<HomeGlassBarState>(find.byType(HomeGlassBar));
    expect(state.position, 0);
    final home = labelOf(tester, 'Home');
    final account = labelOf(tester, 'Account');
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(account, home, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await frames(tester, 5, ms: 16);
    await g.up();
    await frames(tester, 15);
    expect(_tabPage, findsNothing, reason: 'no left swipe');
    expect(state.position, closeTo(0, 0.01));
    await done(tester);
  });

  testWidgets('the bar does not rebuild while the sheet is dragged', (
    tester,
  ) async {
    await pumpHome(tester);
    final before = tester.widget<HomeGlassBar>(find.byType(HomeGlassBar));
    final from = tester.getCenter(find.byKey(const ValueKey('home-where-to')));
    final g = await tester.startGesture(from);
    var rebuilds = 0;
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 16));
      final now = tester.widget<HomeGlassBar>(find.byType(HomeGlassBar));
      if (!identical(now, before)) rebuilds++;
    }
    await g.up();
    await frames(tester, 15);
    expect(rebuilds, 0);
    await done(tester);
  });

  testWidgets('a new text scale rebuilds the bar so the labels re-fit', (
    tester,
  ) async {
    await pumpHome(tester);
    final before = tester.widget<HomeGlassBar>(find.byType(HomeGlassBar));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump();
    final after = tester.widget<HomeGlassBar>(find.byType(HomeGlassBar));
    expect(identical(before, after), isFalse);
    expect(
      MediaQuery.textScalerOf(
        tester.element(find.byType(HomeGlassBar)),
      ).scale(10),
      closeTo(13, 0.01),
    );
    await done(tester);
  });
}

/// A tab page in Home's tab layer (Payment or Account).
final _tabPage = find.byWidgetPredicate(
  (w) =>
      w is WalletAndPaymentsScreen || w is AccountHomePage || w is RideHistory,
);
