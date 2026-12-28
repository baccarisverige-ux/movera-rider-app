// RIDER-PLACE-ACCURACY, rider part (Rules plan/reports/rider-location,
// FABLE-1 point 3 and repair 4, FABLE-2 point 4): the rider's live place is
// sent with its accuracy (accuracyM, contract and server have it), and a fix
// worse than 100 m or with Precise off is not sent at all: the driver must
// never see a place hundreds of metres off as if it were exact. No new words,
// no change of when sharing starts.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);

/// A phone where location is allowed and gives a fix of [accuracy] m;
/// [approximateOnly]: iOS "Precise: Off" / Android "Approximate".
class _Repo extends LocationRepository {
  _Repo({required this.accuracy, this.approximateOnly = false});
  final double accuracy;
  final bool approximateOnly;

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

class _Phone {
  _Phone(this.repo);
  final _Repo repo;
  final bodies = <Map<String, Object?>>[];

  late final api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((r) async {
      bodies.add(jsonDecode(r.body) as Map<String, Object?>);
      return http.Response('{}', 200);
    }),
  );

  List<Map<String, Object?>> get points => [
    for (final b in bodies)
      if (b['sharing'] == true) b,
  ];

  Widget app() => MaterialApp(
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
        senders: liveLocationSenders(api),
        onAdjust: (_) async => false,
        // The app's own read and check, on a fake phone.
        fix: () => currentRideFix(repo),
        allowed: () => rideLocationAllowed(repo),
      ),
    ),
  );
}

/// LOC-6c: nothing goes out until the app has read the trip from the
/// server; these tests start with their trips read (an own ride).
void _tripsReadFromServer() {
  GuestNames.instance.clearForTest();
  for (final id in const ['trp_1', 'trp_2', 'trp_old']) {
    GuestNames.instance.readTrip({'tripId': id});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const Key('share-location-switch'));

  setUp(() {
    // T20 (4): on by default; these tests switch it on by hand, so the ride
    // was switched off by hand before.
    SharedPreferences.setMockInitialValues({
      ShareLocationMemory.offKey: 'trp_1',
    });
    _tripsReadFromServer();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
  }

  Future<_Phone> shareOn(WidgetTester t, _Repo repo) async {
    final phone = _Phone(repo);
    await t.pumpWidget(phone.app());
    await settle(t);
    await t.tap(toggle);
    await settle(t);
    // Two more send ticks (8 s each).
    for (var i = 0; i < 2; i++) {
      await t.pump(const Duration(seconds: 8));
      await settle(t);
    }
    return phone;
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await settle(t);
  }

  testWidgets('a 5 m fix is sent with accuracyM 5', (t) async {
    final phone = await shareOn(t, _Repo(accuracy: 5));
    expect(phone.points, isNotEmpty);
    for (final p in phone.points) {
      expect(p['accuracyM'], 5, reason: 'sent: $p');
      expect(p['lat'], 59.3310);
      expect(p['lng'], 18.06);
    }
    await end(t);
  });

  testWidgets('a fix 900 m unsure is not sent (Fable RED 1, stricter: not '
      'even with accuracyM)', (t) async {
    final phone = await shareOn(t, _Repo(accuracy: 900));
    expect(phone.points, isEmpty, reason: 'sent: ${phone.points}');
    // Fable RED 1 as written.
    expect(phone.points.every((p) => p['accuracyM'] != null), isTrue);
    await end(t);
  });

  testWidgets('the edge: 100 m is sent, 100.5 m is not', (t) async {
    final ok = await shareOn(t, _Repo(accuracy: 100));
    expect(ok.points, isNotEmpty);
    expect(ok.points.first['accuracyM'], 100);
    await end(t);
    final bad = await shareOn(t, _Repo(accuracy: 100.5));
    expect(bad.points, isEmpty, reason: 'sent: ${bad.points}');
    await end(t);
  });

  testWidgets('Precise off: even a fix that says 20 m is not sent', (t) async {
    final phone = await shareOn(t, _Repo(accuracy: 20, approximateOnly: true));
    expect(phone.points, isEmpty, reason: 'sent: ${phone.points}');
    await end(t);
  });

  testWidgets('no change of when sharing starts: the switch still turns on '
      'with a bad fix (as indoors today), nothing is sent', (t) async {
    final phone = await shareOn(t, _Repo(accuracy: 900));
    expect(t.widget<Switch>(toggle).value, isTrue);
    expect(phone.points, isEmpty);
    await end(t);
  });

  testWidgets('LOC-6c: a fix that says 0 m (the phone does not know its '
      'width) is not sent as exact', (t) async {
    final phone = await shareOn(t, _Repo(accuracy: 0));
    expect(phone.points, isEmpty, reason: 'sent: ${phone.points}');
    await end(t);
  });
}
