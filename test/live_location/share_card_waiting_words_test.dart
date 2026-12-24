// The boss's question on LOC-6a (Rules ANSWERS-B 12:08 UTC): when nothing
// is sent (a rough fix, Precise off), what does the rider's card show?
// Today it keeps saying "{driver} sees exactly where you are" with the
// switch on, which is not true then. It says the existing waiting sentence
// "Finding your location…" (homeFindingLocation) until a place the app
// may send is there; then the old words come back. No new words.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);
const _exact = 'Ali sees exactly where you are. Stops at pickup.';
const _finding = 'Finding your location…';

class _Repo extends LocationRepository {
  _Repo({required this.accuracy, this.approximateOnly = false});
  double accuracy;
  bool approximateOnly;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<bool> isApproximateOnly() async => approximateOnly;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 59.3310,
    longitude: 18.06,
    timestamp: DateTime.now(),
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
    hasAccuracy: true,
  );
}

Widget _app(_Repo repo) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: RideLocationTools(
      tripId: 'trp_1',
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
            jsonDecode(r.body);
            return http.Response('{}', 200);
          }),
        ),
      ),
      onAdjust: (_) async => false,
      fix: () => currentRideFix(repo),
      allowed: () => rideLocationAllowed(repo),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const Key('share-location-switch'));

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
  }

  Future<void> switchOn(WidgetTester t, _Repo repo) async {
    await t.pumpWidget(_app(repo));
    await settle(t);
    await t.tap(toggle);
    await settle(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await settle(t);
  }

  testWidgets('switch off: the card says what sharing would do (as today)', (
    t,
  ) async {
    await t.pumpWidget(_app(_Repo(accuracy: 5)));
    await settle(t);
    expect(find.text(_exact), findsOneWidget);
    expect(find.text(_finding), findsNothing);
    await end(t);
  });

  testWidgets('on with a 5 m fix: "sees exactly where you are"', (t) async {
    await switchOn(t, _Repo(accuracy: 5));
    expect(find.text(_exact), findsOneWidget);
    expect(find.text(_finding), findsNothing);
    await end(t);
  });

  testWidgets('on with a 900 m fix (nothing is sent): "Finding your '
      'location…", never "sees exactly"', (t) async {
    await switchOn(t, _Repo(accuracy: 900));
    expect(find.text(_exact), findsNothing);
    expect(find.text(_finding), findsOneWidget);
    await end(t);
  });

  testWidgets('on with Precise off (nothing is sent): "Finding your '
      'location…"', (t) async {
    await switchOn(t, _Repo(accuracy: 20, approximateOnly: true));
    expect(find.text(_exact), findsNothing);
    expect(find.text(_finding), findsOneWidget);
    await end(t);
  });

  testWidgets('a good fix comes: the old words come back', (t) async {
    final repo = _Repo(accuracy: 900);
    await switchOn(t, repo);
    expect(find.text(_finding), findsOneWidget);
    repo.accuracy = 8;
    // The next read (the send interval).
    await t.pump(const Duration(seconds: 9));
    await settle(t);
    expect(find.text(_exact), findsOneWidget);
    expect(find.text(_finding), findsNothing);
    await end(t);
  });
}
