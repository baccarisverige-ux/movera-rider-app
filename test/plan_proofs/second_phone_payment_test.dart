import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../zone_config/zone_config_fakes.dart';

/// Money, tests only (worker 5, 2026-12-22), row 7: the payment method is
/// changed on a second phone while the ride's screen is open on this one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const rideId = 'g7-live2-trip';
  const driver = MatchedDriver(id: 'drv-1', firstName: 'Ali');
  late RideRealtime savedRealtime;
  late RiderConfigRepository savedConfig;
  late ApiRideRealtime live;

  RideSnapshot snapshot() => RideSnapshot(
    status: RideStatus.driverArriving,
    savedAt: DateTime.now(),
    pickupAddress: 'Sveavägen 1',
    destinationAddress: 'Hornsgatan 2',
    pickupLat: 59.34,
    pickupLng: 18.05,
    destinationLat: 59.31,
    destinationLng: 18.04,
    rideType: 'Movera',
    price: 259,
    paymentMethod: 'Cash',
    paymentMethodId: 'cash',
    rideId: rideId,
    driver: driver,
    version: 4,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    savedRealtime = AppScope.instance.rideRealtime;
    savedConfig = AppScope.instance.riderConfig;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path.endsWith('/trips/$rideId')) {
        return http.Response(
          jsonEncode({
            'tripId': rideId,
            'status': 'in_trip',
            'version': 5,
            'fare': {'amountMinor': 25900, 'currency': 'SEK'},
            // Another phone moved this ride to the card.
            'paymentMethod': 'card',
            'paymentMethodId': 'pm_visa',
            'sequence': 5,
            'updatedAt': '2026-11-01T22:00:00Z',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({
          'code': 'not_found',
          'message': 'no',
          'requestId': 'r',
          'retryable': false,
        }),
        404,
        headers: {'content-type': 'application/json'},
      );
    });
    final api = ApiClient(
      client: client,
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.test.invalid',
        authRequired: false,
      ),
    );
    live = ApiRideRealtime(
      api: api,
      followStream: false,
      pollInterval: const Duration(minutes: 5),
    );
    AppScope.instance.rideRealtime = live;
    AppScope.instance.riderConfig = EditedZoneConfigs({
      'Z001': {
        'routeChange': {'on': true, 'beforePickup': false},
      },
    });
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.driverArriving, id: rideId)
      ..authoritativeVersion = 4;
    await RideSnapshotStore.save(snapshot());
  });

  tearDown(() {
    AppScope.instance.rideRealtime = savedRealtime;
    AppScope.instance.riderConfig = savedConfig;
    live.dispose();
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('home')),
      ),
    );
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  testWidgets('row 7: a ride moved to a card on another phone is not shown '
      'as pay in the car here', (tester) async {
    await show(
      tester,
      const WaitingForDriver(
        pickupAddress: 'Sveavägen 1',
        destinationAddress: 'Hornsgatan 2',
        pickupPosition: LatLng(59.34, 18.05),
        destinationPosition: LatLng(59.31, 18.04),
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'Cash',
        driver: driver,
        rideId: rideId,
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    final texts = [
      for (final e in find.byType(Text).evaluate())
        ?((e.widget as Text).data ??
            (e.widget as Text).textSpan?.toPlainText()),
    ];
    debugPrint('ROW 7 screen: $texts');
    expect(
      AppScope.instance.ride.status,
      RideStatus.tripInProgress,
      reason: 'set-up: the answer of the server was taken',
    );
    expect(
      texts.where((t) => t.contains('Pay in car') || t == 'Pay in the car'),
      isEmpty,
    );
  });
}
