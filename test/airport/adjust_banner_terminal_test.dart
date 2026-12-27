import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/pickup_move_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// "Adjust pickup" on the blue banner of the ride screen names the terminal
/// it moves to, as the two other ways of moving a pickup do
/// (L-MOVED-PICKUP-TERMINAL): beside a terminal its `airportPointId` is sent,
/// away from one none is.
void main() {
  // The demo server's Bromma airport has one point.
  const terminal = AirportPoint(
    pointId: 'bma_main',
    label: 'Bromma Airport',
    at: GeoPoint(59.3546, 17.9413),
  );
  const airport = AirportPickup(
    airportId: 'BMA',
    code: 'BMA',
    name: 'Stockholm Bromma',
    city: 'Stockholm',
    center: GeoPoint(59.3546, 17.9413),
    radiusMeters: 1500,
    points: [terminal],
  );

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    AirportPlaceMemory.clear();
    L10n.use('en');
  });

  /// Opens the ride screen beside the airport and moves the pickup to [to]
  /// as the banner's button does.
  Future<bool> adjust(
    WidgetTester t,
    GeoPoint to, {
    PickupMoveController? mover,
  }) async {
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle)
      ..restoreFromBackend(RideStatus.driverAssigned, id: 'trp_banner');
    await t.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupPosition: const LatLng(59.3550, 17.9430),
          destinationPosition: const LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Apple Pay',
          driver: const MatchedDriver(id: 'd1', firstName: 'Ali'),
          pickupMove: mover,
        ),
      ),
    );
    final banner = find.byType(RideLocationTools, skipOffstage: false);
    for (var i = 0; i < 20 && banner.evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    final tools = t.widget<RideLocationTools>(banner);
    bool? moved;
    unawaited(tools.onAdjust(to).then((v) => moved = v));
    // The lookups end in real time, later on a busy machine: wait for the
    // move itself, at most 10 real seconds. The test's clock stands still
    // meanwhile, so no lookup runs into its own time limit.
    final watch = Stopwatch()..start();
    while (moved == null && watch.elapsed < const Duration(seconds: 10)) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump();
    }
    (AppScope.instance.rideRealtime as MockRideRealtime).holdAssignment();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    expect(moved, isNotNull, reason: 'the move ended');
    return moved!;
  }

  for (final (name, to, point) in const [
    ('8 m from the terminal', GeoPoint(59.35467, 17.9413), 'bma_main'),
    ('80 m from the terminal', GeoPoint(59.35532, 17.9413), null),
  ]) {
    testWidgets('the banner, $name: ${point ?? 'no terminal'}', (t) async {
      final pickups = <Map<String, dynamic>>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final pickup = body['pickup'] as Map<String, dynamic>;
          pickups.add(pickup);
          return http.Response(
            jsonEncode({
              'projection': {
                'tripId': 'trp_banner',
                'version': 5,
                'pickup': pickup,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final moved = await adjust(
        t,
        to,
        mover: PickupMoveController(
          api: api,
          airportAt: (_, _) async => airport,
        ),
      );
      expect(moved, isTrue);
      expect(pickups.single['airportPointId'], point);
      expect(pickups.single['lat'], to.latitude);
    });
  }

  testWidgets('the app\'s own mover looks the airport up', (t) async {
    expect(AppScope.instance.airports.known, isEmpty, reason: 'set-up');
    await adjust(t, const GeoPoint(59.35467, 17.9413));
    expect(
      AppScope.instance.airports.known.map((a) => a.airportId),
      contains('BMA'),
    );
  });
}
