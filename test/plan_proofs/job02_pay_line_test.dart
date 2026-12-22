import 'dart:async';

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
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan job 2 (B11): "Finding your driver" names the ride's real payment
/// method. Also plan job 15 (B10): no raise row when no step fits.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });
  tearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);

  Future<FindingDriverController> open(
    WidgetTester tester, {
    required String label,
    required String brand,
    double price = 3,
    Duration searching = Duration.zero,
  }) async {
    const rideId = 'plan-job-2';
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
      'paymentMethodId': brand,
    };
    AppScope.instance.ride
      ..rideId = rideId
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = 1
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = brand;
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    unawaited(
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Pickup 1',
            destinationAddress: 'Destination 2',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: price,
            paymentMethod: label,
            paymentMethodId: brand,
            realtime: realtime,
            searchStartedAt: DateTime.now().subtract(searching),
            controller: controller,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 2));
    return controller;
  }

  String payLine(WidgetTester tester) => tester
      .widget<SearchAddressCard>(
        find.byType(SearchAddressCard, skipOffstage: false),
      )
      .payLine;

  testWidgets('control: a cash ride says Pay in the car', (tester) async {
    await open(tester, label: 'Pay in car', brand: 'cash');
    expect(payLine(tester), contains('Pay in the car'));
  });

  testWidgets('an Apple Pay ride says Apple Pay', (tester) async {
    await open(tester, label: 'Apple Pay', brand: 'apple');
    expect(payLine(tester), contains('Apple Pay'));
    expect(payLine(tester), isNot(contains('Pay in the car')));
  });

  testWidgets('a saved-card ride says the card', (tester) async {
    await open(tester, label: 'Visa •••• 4242', brand: 'card:pm_visa4242');
    expect(payLine(tester), contains('4242'));
    expect(payLine(tester), isNot(contains('Pay in the car')));
  });

  testWidgets('no "Pay in the car" anywhere on an Apple Pay search', (
    tester,
  ) async {
    await open(tester, label: 'Apple Pay', brand: 'apple');
    final texts = tester
        .widgetList<Text>(
          find.textContaining('Pay in the car', skipOffstage: false),
        )
        .map((t) => t.data)
        .toList();
    expect(texts, isEmpty);
  });

  const row = ValueKey('raise-bid-row');

  testWidgets('B10 control: a 200 kr ride shows the raise row', (tester) async {
    await open(
      tester,
      label: 'Pay in car',
      brand: 'cash',
      price: 200,
      searching: const Duration(seconds: 50),
    );
    expect(find.byKey(row, skipOffstage: false), findsOneWidget);
  });

  testWidgets('B10: a 3 kr ride (limit 6 kr) shows no raise row when no step '
      'fits', (tester) async {
    final c = await open(
      tester,
      label: 'Pay in car',
      brand: 'cash',
      searching: const Duration(seconds: 50),
    );
    expect(c.maxOfferPrice, 6);
    final shown = tester.widgetList<RaiseBidRow>(
      find.byType(RaiseBidRow, skipOffstage: false),
    );
    for (final r in shown) {
      expect(
        r.steps.where((s) => s <= r.maxIncrease!),
        isEmpty,
        reason: 'set-up: no step (${r.steps}) fits',
      );
    }
    expect(shown, isEmpty, reason: 'nothing in the row can be used');
  });
}
