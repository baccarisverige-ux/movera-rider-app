// LOC-6c, ANSWERS-B 14:08 UTC (tests only): sharing is ON for what the
// phone takes as an own ride and points have gone out; then the guest's
// name arrives from the server (the rider's TripProjection.guestName, server
// src/trips/projection.ts:431, read by RideProjection.toSnapshot). The
// location tools go away (the waiting screen's rule,
// waiting_for_driver_location.dart:23: no RideLocationTools while the ride
// has a guest name), the LAST call is { sharing: false } and no point
// follows.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _trip = 'trp_late_guest';
const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const Key('share-location-switch'));
  final bodies = <Map<String, Object?>>[];

  List<Map<String, Object?>> points() => [
    for (final b in bodies)
      if (b['sharing'] == true) b,
  ];

  final tools = RideLocationTools(
    tripId: _trip,
    phase: AdjustPickupPhase.driverComing,
    pickup: const GeoPoint(59.33, 18.06),
    driverName: 'Ali',
    settings: _on,
    senders: liveLocationSenders(
      ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, Object?>);
          return http.Response('{}', 200);
        }),
      ),
    ),
    onAdjust: (_) async => false,
    allowed: () async => true,
    fix: () async =>
        (point: const GeoPoint(59.3310, 18.06), accuracyMeters: 5.0),
  );

  /// The waiting screen's rule for the tools (waiting_for_driver_location
  /// .dart:23): none while the ride has a guest name.
  Widget screen() => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ListenableBuilder(
        listenable: GuestNames.instance,
        builder: (_, _) => GuestNames.instance.of(_trip) != null
            ? const SizedBox.shrink()
            : tools,
      ),
    ),
  );

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
  }

  testWidgets('sharing on, points out; the guest name arrives from the '
      'server: the tools go away, the last call is sharing false, no point '
      'follows', (t) async {
    SharedPreferences.setMockInitialValues({});
    GuestNames.instance.clearForTest();
    // The trip as the server first sent it: no guest name (yet).
    RideProjection.toSnapshot({
      'tripId': _trip,
      'status': 'driver_to_pickup',
      'version': 3,
      'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'A'},
      'dropoff': {'lat': 59.31, 'lng': 18.07, 'address': 'B'},
    });
    await t.pumpWidget(screen());
    await settle(t);
    // T20 (4): on by default, no tap.
    expect(t.widget<Switch>(toggle).value, isTrue);
    await t.pump(const Duration(seconds: 8));
    await settle(t);
    expect(points().length, greaterThanOrEqualTo(2), reason: '$bodies');

    // Read again from the server: now it says the ride is a guest's.
    RideProjection.toSnapshot({
      'tripId': _trip,
      'status': 'driver_to_pickup',
      'version': 4,
      'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'A'},
      'dropoff': {'lat': 59.31, 'lng': 18.07, 'address': 'B'},
      'guestName': 'Alva',
    });
    await settle(t);
    expect(find.byType(RideLocationTools), findsNothing);
    expect(bodies.last, {'sharing': false}, reason: 'the driver was not told');
    final sent = bodies.length;
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(seconds: 8));
      await settle(t);
    }
    expect(bodies, hasLength(sent), reason: 'a call followed: $bodies');
    expect(bodies.last, {'sharing': false});

    await t.pumpWidget(const SizedBox());
    await settle(t);
    GuestNames.instance.clearForTest();
  });
}
