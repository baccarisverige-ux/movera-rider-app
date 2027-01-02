import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_address_card.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// HOME-LOW-STOP-TUCK STEP 1 (Fable condition at APPLEBAR GO, 2026-12-08):
/// on 393x852 closing the Schedule flow measured the down stop at 3675 pt
/// and the shape flipped to short and back. A measure taken while Home is
/// covered, offstage or in a route transition is ignored, and one taller
/// than the screen is rejected: the shape never changes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    Home.debugDownMeasure = null;
    Home.debugBookLaterAvailable = null;
  });

  const size = Size(393, 852);

  Future<void> frames(WidgetTester t, int n, [void Function()? each]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 16));
      each?.call();
    }
  }

  Future<void> pumpHome(WidgetTester t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(t.view.reset);
    Home.debugBookLaterAvailable = true;
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  final sheet = find.byKey(const ValueKey('home-sheet-surface'));

  /// The whole Plan ahead card above the sheet's content end (the shape:
  /// whole card vs short).
  bool cardShown(WidgetTester t) {
    final card = find.byType(HomeAddressCard, skipOffstage: false);
    if (card.evaluate().isEmpty) return false;
    return t.getRect(card.first).bottom <= size.height - 34;
  }

  for (final from in ['Home', 'Payment']) {
    testWidgets('step 1 at 393x852: no down-stop measure is taken while the '
        'Schedule flow (from $from) covers Home or is in its route '
        'transition, opening and closing', (t) async {
      await pumpHome(t);
      // In the flow = the flow's page is in the tree (pushed, shown, or
      // still sliding away): Home is covered or in a route transition.
      bool inFlow() => find
          .byType(RoutePickerPage, skipOffstage: false)
          .evaluate()
          .isNotEmpty;
      final duringFlow = <double>[];
      Home.debugDownMeasure = (px) {
        if (inFlow()) duringFlow.add(px);
        return px;
      };
      // ACTIVITY-TAB (owner 2026-12-08): old bar Schedule tab -> Home's
      // Later button; from Payment the rider goes Home first, then Later.
      if (from == 'Payment') {
        await t.tap(find.text('Payment').last);
        await frames(t, 40);
        await t.tap(
          find.descendant(
            of: find.byKey(const ValueKey('home-tab-bar-surface')),
            matching: find.text('Home'),
          ),
        );
        await frames(t, 40);
      }
      await t.tap(find.byKey(const ValueKey('home-schedule-later')));
      await t.pump();
      await frames(t, 60);
      expect(find.byType(RoutePickerPage), findsOneWidget);
      await moveraNavigatorKey.currentState!.maybePop();
      await t.pump();
      // The pop transition (and its last frame) is still "in the flow".
      await frames(t, 40);
      expect(find.byType(RoutePickerPage), findsNothing);
      expect(
        duringFlow,
        isEmpty,
        reason:
            'measures taken while covered / in transition '
            '(${duringFlow.length}): ${duringFlow.take(8).toList()}',
      );
      await done(t);
    });
  }

  testWidgets('step 1 at 393x852: replay "flow closes" with the bogus 3675 pt '
      'measure: the shape never changes and the sheet never moves', (t) async {
    await pumpHome(t);
    final shown0 = cardShown(t);
    final top0 = t.getRect(sheet).top;
    var bogus = false;
    Home.debugDownMeasure = (px) => bogus ? 3675 : px;
    // ACTIVITY-TAB: old bar Schedule tab -> Home's Later button.
    await t.tap(find.byKey(const ValueKey('home-schedule-later')));
    await t.pump();
    await frames(t, 60);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    // On the phone the bogus measure came while the flow closed.
    bogus = true;
    await moveraNavigatorKey.currentState!.maybePop();
    await t.pump();
    final shapes = <bool>[];
    final tops = <double>[];
    void look() {
      if (find.byType(RoutePickerPage).evaluate().isNotEmpty) return;
      shapes.add(cardShown(t));
      tops.add(t.getRect(sheet).top);
    }

    await frames(t, 40, look);
    bogus = false;
    await frames(t, 40, look);
    expect(shapes, isNotEmpty);
    expect(
      shapes.every((s) => s == shown0),
      isTrue,
      reason: 'whole card at rest: $shown0; while closing: $shapes',
    );
    expect(
      tops.every((y) => (y - top0).abs() <= 0.5),
      isTrue,
      reason: 'sheet top $top0; while closing: $tops',
    );
    await done(t);
  });

  testWidgets('step 1 at 393x852: a measure taller than the screen is '
      'rejected even with Home shown and at rest', (t) async {
    await pumpHome(t);
    final shown0 = cardShown(t);
    final top0 = t.getRect(sheet).top;
    Home.debugDownMeasure = (_) => 3675;
    // Home rebuilds (a text-size-free change: a tab round trip is not
    // needed; a plain rebuild schedules the measure).
    final shapes = <bool>[];
    final tops = <double>[];
    for (var i = 0; i < 30; i++) {
      // ignore: invalid_use_of_protected_member
      t.state(find.byType(Home)).setState(() {});
      await t.pump(const Duration(milliseconds: 16));
      shapes.add(cardShown(t));
      tops.add(t.getRect(sheet).top);
    }
    expect(shapes.every((s) => s == shown0), isTrue, reason: '$shapes');
    expect(
      tops.every((y) => (y - top0).abs() <= 0.5),
      isTrue,
      reason: 'sheet top $top0: $tops',
    );
    await done(t);
  });
}
