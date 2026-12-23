import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// Owner, live test 2026-10-26 (N4): "the app suggests adding more money but
/// the rider cannot". Reproduced in Chromium (390 × 844): the raise card
/// appears inside the search sheet at its minimum height; the step buttons
/// sit at the screen's bottom edge and "Set new price", the price field and
/// "Keep waiting" are below it. A swipe on the sheet body did nothing (the
/// body's scroll view swallowed it); only the 22 px handle moved the sheet.
/// No raise-price request was ever sent.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // The box stands under the address card (owner 2026-12-22): seen at the
    // low stop with real letters, not with the test font's square ones.
    await loadRealFonts();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  const rideId = 'n4-raise';

  Future<void> openFinding(
    WidgetTester tester, {
    int searchedSec = 50,
    double safeBottom = 0,
    double safeTop = 0,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.padding = FakeViewPadding(top: safeTop, bottom: safeBottom);
    tester.view.viewPadding = FakeViewPadding(top: safeTop, bottom: safeBottom);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    final server = InProcessMockClient();
    final api = ApiClient(client: server);
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    server.rides[rideId] = {
      'id': rideId,
      'status': 'findingDriver',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'categoryId': 'economy',
      'paymentMethodId': 'cash',
    };
    AppScope.instance.ride
      ..rideId = rideId
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = 1
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Center(child: Text('n4-home'))),
        ),
      ),
    );
    nav.currentState!.push(
      RideStageTransition(
        FindingDrivers(
          pickupAddress: 'Klockarvägen 37, Södertälje',
          destinationAddress: 'Stockholm Central Station, Centralplan 15',
          pickupPosition: const LatLng(59.1962, 17.6279),
          destinationPosition: const LatLng(59.33, 18.0587),
          rideType: 'Movera',
          price: 824,
          paymentMethod: 'Cash',
          realtime: realtime,
          // The raise card shows after 45 s of searching (and the search
          // has not reached the 3-minute "still looking" mark).
          searchStartedAt: DateTime.now().subtract(
            Duration(seconds: searchedSec),
          ),
          controller: controller,
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (
      var i = 0;
      i < 40 && find.text('Keep waiting').evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Let the sheet settle where the card put it.
    await tester.pump(const Duration(milliseconds: 900));
  }

  // Owner 2026-11-30 (v0.18.192 searchingSheet.raise): the raise is one
  // small row, closed by default; opened, its steps and Raise are on screen.
  //
  // L-N4-RANDOM (2026-12-22): the words above the row change during the
  // search (one or two lines), and the row grows for 280 ms after the tap.
  // Measured at rest, Raise stood up to 34 points below the screen's end; a
  // busy test machine reached the next words and failed at random. So: every
  // phase, at rest, with and without the phone's home bar.
  for (final (searched, bar) in [
    (50, 0.0),
    (50, 34.0),
    (62, 34.0),
    (75, 0.0),
    (75, 34.0),
    (100, 34.0),
    (170, 34.0),
  ]) {
    testWidgets('the raise row is closed; opened, the steps and Raise are '
        'reachable ($searched s, bar $bar)', (tester) async {
      await openFinding(tester, searchedSec: searched, safeBottom: bar);
      final row = find.textContaining(
        'Add money for faster pickup',
        findRichText: true,
      );
      expect(row, findsOneWidget);
      expect(find.byKey(const ValueKey('raise-bid-confirm')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('raise-bid-toggle')));
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final confirm = find.byKey(const ValueKey('raise-bid-confirm'));
      expect(confirm, findsOneWidget);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(844 - bar));
    });
  }

  // Small screens: Raise is seen, and the sheet leaves the Safety Kit button
  // on the map free, also pulled to its top (L-SAFETY-SMALL-SCREEN).
  for (final (size, top, bar) in [
    (const Size(320, 568), 20.0, 0.0),
    (const Size(360, 640), 24.0, 48.0),
  ]) {
    testWidgets('${size.width.round()} x ${size.height.round()}: Raise is '
        'seen and the Safety Kit button is free', (tester) async {
      await openFinding(tester, size: size, safeTop: top, safeBottom: bar);
      final kit = find.byKey(const ValueKey('trip-safety-button'));
      final toggle = find.byKey(const ValueKey('raise-bid-toggle'));
      void kitIsFree() {
        expect(kit.hitTestable(), findsOneWidget);
        final sheet = tester
            .getRect(find.byKey(const ValueKey('finding-sheet-card')))
            .top;
        expect(sheet - tester.getRect(kit).bottom, greaterThanOrEqualTo(8));
      }

      // The closed row is under the screen's end here: pulled up once.
      await tester.dragFrom(
        Offset(size.width / 2, size.height - 60 - bar),
        const Offset(0, -140),
      );
      await tester.pump(const Duration(milliseconds: 700));
      kitIsFree();
      await tester.tap(toggle);
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final confirm = find.byKey(const ValueKey('raise-bid-confirm'));
      expect(confirm.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(confirm).bottom,
        lessThanOrEqualTo(size.height - bar),
      );
      kitIsFree();
      await tester.flingFrom(
        Offset(size.width / 2, size.height - 100 - bar),
        const Offset(0, -200),
        1500,
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      kitIsFree();
    });
  }

  // Owner N6: the search map reads the route from above (no tilt with zoom).
  testWidgets('N6: the search map stays flat', (tester) async {
    await openFinding(tester);
    final maps = find.byType(CustomGoogleMap);
    expect(maps, findsWidgets);
    for (final map in tester.widgetList<CustomGoogleMap>(maps)) {
      expect(map.tiltWithZoom, isFalse);
    }
  });

  testWidgets('a drag on the sheet body moves the sheet', (tester) async {
    await openFinding(tester);
    final row = find.textContaining(
      'Add money for faster pickup',
      findRichText: true,
    );
    // Owner build 52 (2026-12-04): the sheet no longer jumps to the top
    // when the raise row appears; it rests on its low stop. Pull it up by
    // its text first (not the handle), then down, then up again.
    await tester.drag(row, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 600));
    final before = tester.getRect(row);
    await tester.drag(row, const Offset(0, 220));
    await tester.pump(const Duration(milliseconds: 600));
    final down = tester.getRect(row);
    expect(down.top, greaterThan(before.top + 100));
    await tester.drag(row, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(row).top, lessThan(down.top - 100));
  });
}
