// M3 (L-RIDER-LARGE-TEXT, G's own finding): on the searching screen the
// sheet at its highest stop covered part of the Safety Kit button with
// large text: the top stop assumed a 48 point button. Now, as on the ride
// screen (33005290, L-SAFETY-SMALL-SCREEN), the highest stop ends 8 points
// under the button at every text size; screens at normal text keep their
// stops.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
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

final _safety = find.byKey(const ValueKey('trip-safety-button'));
final _sheet = find.byKey(const ValueKey('finding-sheet-card'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  const rideId = 'm3-search';

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openSearch(
    WidgetTester t,
    Size size,
    double top,
    double bottom,
    double text,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = FakeViewPadding(top: top, bottom: bottom)
      ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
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
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Center(child: Text('m3-home'))),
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
          searchStartedAt: DateTime.now(),
          controller: controller,
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    );
    await t.pump();
    await rest(t);
  }

  Future<void> toTop(WidgetTester t, Size size) async {
    for (var i = 0; i < 3; i++) {
      await t.flingFrom(
        Offset(size.width / 2, t.getTopLeft(_sheet).dy + 10),
        const Offset(0, -300),
        2000,
      );
      await rest(t);
    }
  }

  Future<void> leave(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  for (final (name, size, top, bottom) in [
    ('320 x 568', const Size(320, 568), 20.0, 0.0),
    ('360 x 640', const Size(360, 640), 24.0, 0.0),
    ('390 x 844', const Size(390, 844), 47.0, 34.0),
  ]) {
    for (final text in const [1.0, 2.0, 3.12]) {
      testWidgets('$name, text $text: the highest stop leaves the Safety '
          'Kit button free (8 points)', (t) async {
        await openSearch(t, size, top, bottom, text);
        final button = t.getRect(_safety);
        await toTop(t, size);
        expect(
          t.getTopLeft(_sheet).dy - button.bottom,
          greaterThanOrEqualTo(8 - 0.5),
          reason: 'the sheet top under the button',
        );
        // Points inside the round-ended pill (radius 28): its top and
        // bottom edge in the middle, and both ends on the middle line.
        for (final at in [
          Offset(button.center.dx, button.top + 4),
          Offset(button.center.dx, button.bottom - 4),
          Offset(button.left + 28, button.center.dy),
          Offset(button.right - 28, button.center.dy),
        ]) {
          // Only the sheet is this order's: another layer over the button
          // (the "Connection lost" banner of this test's offline feed at
          // 3.12) is written in REPORT-G, not judged here.
          expect(_sheetTakes(t, at), isFalse, reason: 'a tap at $at');
        }
        await leave(t);
      });
    }
  }

  // Normal text on 390 x 844: the stops are exactly as before (measured on
  // 44954c99 before the change).
  testWidgets('390 x 844, text 1.0: the top stop stays where it was', (
    t,
  ) async {
    await openSearch(t, const Size(390, 844), 47, 34, 1);
    final low = t.getTopLeft(_sheet).dy;
    await toTop(t, const Size(390, 844));
    // ignore: avoid_print
    print('M3 390x844 stops: low $low, top ${t.getTopLeft(_sheet).dy}');
    expect(low, moreOrLessEquals(_low390, epsilon: 0.5));
    expect(t.getTopLeft(_sheet).dy, moreOrLessEquals(_top390, epsilon: 0.5));
    await leave(t);
  });
}

const double _low390 = 557.04;
const double _top390 = 119.0;

/// The sheet takes a tap at [at] (it lies over the button there).
bool _sheetTakes(WidgetTester t, Offset at) {
  final sheet = <RenderObject>{
    for (final e
        in find
            .descendant(
              of: _sheet,
              matching: find.byWidgetPredicate((_) => true),
            )
            .evaluate())
      if (e.renderObject != null) e.renderObject!,
    for (final e in _sheet.evaluate())
      if (e.renderObject != null) e.renderObject!,
  };
  return t.hitTestOnBinding(at).path.any((e) => sheet.contains(e.target));
}
