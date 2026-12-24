// LOC-6c, the restart gap (Rules ANSWERS-B 13:22 UTC; sharing is on in
// Sweden since 13:34): after an app restart the phone does not know yet
// that a ride is for a guest (the guest name is memory only and comes back
// with the trip from the server). "Share my location" comes back by itself
// for the ride (decision 274), so the booker's place could go out as the
// guest's. Nothing goes out until the trip has been read back from the
// server; then an own ride goes out, a guest ride never does.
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
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'movera_share_location_trip';
const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Map<String, Object?>> bodies;

  List<Map<String, Object?>> points() => [
    for (final b in bodies)
      if (b['sharing'] == true) b,
  ];

  Widget app(String trip) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: RideLocationTools(
        tripId: trip,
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
      ),
    ),
  );

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
  }

  /// The app was killed with sharing on for [trip] and opened again: the
  /// choice is on the phone, the guest name is not (memory only).
  Future<void> restarted(WidgetTester t, String trip) async {
    bodies = [];
    GuestNames.instance.clearForTest();
    SharedPreferences.setMockInitialValues({_key: trip});
    await t.pumpWidget(app(trip));
    await settle(t);
  }

  Future<void> tick(WidgetTester t) async {
    await t.pump(const Duration(seconds: 8));
    await settle(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await settle(t);
    GuestNames.instance.clearForTest();
  }

  testWidgets('restart, a GUEST ride: nothing goes out before the trip is '
      'read back, and nothing after (the server says it is a guest\'s)', (
    t,
  ) async {
    await restarted(t, 'trp_guest');
    await tick(t);
    expect(points(), isEmpty, reason: 'sent before the trip was read back');
    // The trip comes back from the server: it is for a guest.
    GuestNames.instance.readTrip({'tripId': 'trp_guest', 'guestName': 'Alva'});
    await tick(t);
    await tick(t);
    expect(points(), isEmpty, reason: 'the booker\'s place went out');
    await end(t);
  });

  testWidgets('restart, an OWN ride: nothing before the read; after it the '
      'place goes out', (t) async {
    await restarted(t, 'trp_own');
    await tick(t);
    expect(points(), isEmpty, reason: 'sent before the trip was read back');
    GuestNames.instance.readTrip({'tripId': 'trp_own'});
    await tick(t);
    expect(points(), isNotEmpty, reason: 'own ride never goes out');
    expect(points().last['accuracyM'], 5);
    await end(t);
  });
}
