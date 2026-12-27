// Decision 274 (the owner's report 2026-12-23: "when the rider close the app
// while searching or while on trip or I mean change another application inside
// his phone ... the driver can't see his exact location"): "Share my location"
// comes back by itself when the rider does, on the ride he had it on for.
// While the app is away nothing changes: no GPS, no sending.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'movera_share_location_trip';
const _on = LiveLocationSettings(share: true, adjustPickupMeters: 0);

class _Phone {
  final bodies = <Map<String, Object?>>[];
  int reads = 0;
  bool fixOk = true;
  bool allowed = true;
  double lat = 59.3310;

  /// The server refuses with this reason.
  String? refuse;

  /// The "off" waits for this on its way.
  Completer<void>? slowOff;

  late final api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((r) async {
      final body = jsonDecode(r.body) as Map<String, Object?>;
      if (body['sharing'] == false) await slowOff?.future;
      bodies.add({...body, 'path': r.url.path});
      if (refuse case final reason?) {
        return http.Response(
          jsonEncode({'code': 'conflict', 'reason': reason}),
          409,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    }),
  );

  List<Map<String, Object?>> get points => [
    for (final b in bodies)
      if (b['sharing'] == true) b,
  ];

  Widget app({
    String? trip = 'trp_1',
    LiveLocationSettings settings = _on,
    AdjustPickupPhase phase = AdjustPickupPhase.driverComing,
    Key? key,
  }) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: RideLocationTools(
        key: key,
        tripId: trip,
        phase: phase,
        pickup: const GeoPoint(59.33, 18.06),
        driverName: 'Ali',
        settings: settings,
        senders: liveLocationSenders(api),
        onAdjust: (_) async => false,
        allowed: () async => allowed,
        fix: () async {
          reads++;
          if (!fixOk || !allowed) return null;
          return (point: GeoPoint(lat, 18.06), accuracyMeters: 5.0);
        },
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
  late _Phone phone;

  setUp(() {
    _tripsReadFromServer();
    SharedPreferences.setMockInitialValues({});
    phone = _Phone();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump();
    }
  }

  void go(WidgetTester t, List<AppLifecycleState> states) {
    for (final state in states) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
  }

  const otherApp = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  bool on(WidgetTester t) => t.widget<Switch>(toggle).value;
  Future<String?> saved() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  // T20 (4): on from the start, no tap.
  Future<void> shared(WidgetTester t) async {
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(1));
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    go(t, const [AppLifecycleState.resumed]);
    await settle(t);
  }

  for (final (name, away) in [
    ('another app', otherApp),
    (
      'a locked phone',
      const [AppLifecycleState.inactive, AppLifecycleState.hidden],
    ),
  ]) {
    testWidgets('$name and back: nothing is read or sent meanwhile, then '
        'sharing is on again with one fresh point at once', (t) async {
      await shared(t);
      go(t, away);
      await settle(t);
      expect(on(t), isFalse);
      expect(phone.bodies.last['sharing'], false);
      final (reads, sent) = (phone.reads, phone.bodies.length);
      await t.pump(const Duration(minutes: 3));
      expect(phone.reads, reads, reason: 'no GPS while away');
      expect(phone.bodies, hasLength(sent), reason: 'nothing sent while away');
      phone.lat = 59.3399;
      go(t, back.sublist(away.length == 2 ? 1 : 0));
      await settle(t);
      expect(on(t), isTrue);
      expect(phone.points, hasLength(2));
      expect(phone.points.last['lat'], 59.3399);
      // And it goes on as before.
      await t.pump(const Duration(seconds: 8));
      await settle(t);
      expect(phone.points.length, greaterThan(2));
      await end(t);
    });
  }

  testWidgets('back very soon: the "off" lands before the new point', (
    t,
  ) async {
    await shared(t);
    phone.slowOff = Completer<void>();
    go(t, otherApp);
    await settle(t);
    go(t, back);
    await settle(t);
    expect(phone.points, hasLength(1));
    phone.slowOff!.complete();
    await settle(t);
    expect([for (final b in phone.bodies) b['sharing']], [true, false, true]);
    expect(on(t), isTrue);
    await end(t);
  });

  testWidgets('killed and opened again: on for this ride; only the ride\'s id '
      'was on the phone, never a position', (t) async {
    SharedPreferences.setMockInitialValues({_key: 'trp_1'});
    // The zone's settings and the ride's id come a little later.
    await t.pumpWidget(
      phone.app(trip: null, settings: const LiveLocationSettings(share: false)),
    );
    await settle(t);
    expect(phone.points, isEmpty);
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(1));
    expect(phone.points.single['path'], '/api/v1/trips/trp_1/live-location');
    await end(t);
  });

  testWidgets('what is saved is the ride\'s id and nothing else', (t) async {
    await shared(t);
    final prefs = await SharedPreferences.getInstance();
    // T20 (4): on by default saves nothing; on by hand saves the ride's id.
    expect(prefs.getKeys(), isEmpty);
    await t.tap(toggle);
    await settle(t);
    await t.tap(toggle);
    await settle(t);
    expect(prefs.getKeys(), {_key});
    expect(prefs.getString(_key), 'trp_1');
    await end(t);
  });

  testWidgets('switched off by hand: stays off, also after another app and '
      'a restart', (t) async {
    await shared(t);
    await t.tap(toggle);
    await settle(t);
    expect(on(t), isFalse);
    expect(await saved(), isNull);
    go(t, otherApp);
    await settle(t);
    go(t, back);
    await settle(t);
    expect(on(t), isFalse);
    await t.pumpWidget(phone.app(key: UniqueKey()));
    await settle(t);
    await t.pump(const Duration(minutes: 1));
    expect(on(t), isFalse);
    expect(phone.points, hasLength(1));
    await end(t);
  });

  testWidgets('back on after a restart, then switched off by hand: off', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({_key: 'trp_1'});
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue);
    await t.tap(toggle);
    await settle(t);
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isFalse);
    await end(t);
  });

  // T20 (4): every new ride is on by itself; off by hand stays with its ride.
  testWidgets('a new ride: on by itself; off by hand stays with its ride', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({_key: 'trp_old'});
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue);
    await t.tap(toggle);
    await settle(t);
    expect(on(t), isFalse);
    await t.pumpWidget(phone.app(trip: 'trp_2'));
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points.last['path'], contains('trp_2'));
    await end(t);
  });

  testWidgets('permission taken away meanwhile: off, nothing sent; allowed '
      'again: on again by itself (T20)', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    phone.allowed = false;
    go(t, back);
    await settle(t);
    expect(on(t), isFalse);
    expect(phone.points, hasLength(1));
    phone.allowed = true;
    go(t, otherApp);
    await settle(t);
    go(t, back);
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(2));
    await end(t);
  });

  // Supervisor's list 18:15: with location not allowed the switch jumped back
  // and said nothing. It says why, in words the app already has.
  testWidgets('not allowed: the switch stays off and says location access is '
      'off; allowed again, a tap shares and the line goes', (t) async {
    final why = find.text('Location access is off');
    phone.allowed = false;
    await t.pumpWidget(phone.app());
    await settle(t);
    // T20 (4): on by default, so the line is there at once.
    expect(why, findsOneWidget);
    await t.tap(toggle);
    await settle(t);
    expect(on(t), isFalse);
    expect(phone.points, isEmpty);
    expect(why, findsOneWidget);
    phone.allowed = true;
    await t.tap(toggle);
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(1));
    expect(why, findsNothing);
    await end(t);
  });

  // T20 (4): sharing is on by default, so a refusal no longer ends it for
  // good. Each reason checks the new rule for the same case (more in
  // share_always_test.dart).
  testWidgets('the server says live_location_off after he is back: the '
      'switch goes, no point while the zone says off', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    phone.refuse = 'live_location_off';
    go(t, back);
    await settle(t);
    expect(toggle, findsNothing);
    final points = phone.points.length;
    expect(await saved(), isNull);
    await t.pump(const Duration(minutes: 1));
    await settle(t);
    expect(phone.points, hasLength(points));
    phone.refuse = null;
    await end(t);
  });

  testWidgets('the server says live_location_not_active once after he is '
      'back: the driver still comes, so it goes on', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    phone.refuse = 'live_location_not_active';
    go(t, back);
    await settle(t);
    phone.refuse = null;
    final points = phone.points.length;
    await t.pump(const Duration(seconds: 10));
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points.length, greaterThan(points));
    await end(t);
  });

  testWidgets('the zone does not allow it (any more): not on', (t) async {
    SharedPreferences.setMockInitialValues({_key: 'trp_1'});
    await t.pumpWidget(
      phone.app(
        settings: const LiveLocationSettings(
          share: false,
          adjustPickupMeters: 0,
        ),
      ),
    );
    await settle(t);
    go(t, otherApp);
    await settle(t);
    go(t, back);
    await settle(t);
    expect(phone.points, isEmpty);
    expect(toggle, findsNothing);
    await end(t);
  });

  testWidgets('he gets in: off and forgotten; a driver comes again: on by '
      'itself (T20)', (t) async {
    await shared(t);
    await t.pumpWidget(phone.app(phase: AdjustPickupPhase.searching));
    await settle(t);
    expect(toggle, findsNothing);
    expect(await saved(), isNull);
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue);
    await end(t);
  });

  testWidgets('the ride ends or is cancelled: the choice goes with the ride', (
    t,
  ) async {
    await shared(t);
    await t.tap(toggle);
    await settle(t);
    await t.tap(toggle);
    await settle(t);
    await t.pumpWidget(const SizedBox());
    expect(await saved(), 'trp_1');
    await RideSnapshotStore.clear();
    expect(await saved(), isNull);
  });

  testWidgets('indoors: a first read that fails tries again and nothing is '
      'sent until a real point is there; then at once', (t) async {
    phone.fixOk = false;
    await t.pumpWidget(phone.app());
    await settle(t);
    expect(on(t), isTrue, reason: 'T20 (4): on by default');
    await t.pump(const Duration(seconds: 8));
    await t.pump(const Duration(seconds: 8));
    await settle(t);
    expect(phone.points, isEmpty);
    final reads = phone.reads;
    phone.fixOk = true;
    await t.pump(const Duration(seconds: 8));
    await settle(t);
    expect(phone.reads, greaterThan(reads));
    expect(phone.points, isNotEmpty);
    await end(t);
  });

  testWidgets('back indoors: the old place is never sent as a new one', (
    t,
  ) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    phone.fixOk = false;
    go(t, back);
    await settle(t);
    await t.pump(const Duration(seconds: 24));
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(1), reason: 'no old point');
    phone
      ..fixOk = true
      ..lat = 59.3377;
    await t.pump(const Duration(seconds: 8));
    await settle(t);
    expect(phone.points[1]['lat'], 59.3377);
    await end(t);
  });

  testWidgets('opened in the background: no GPS, no sending until he is '
      'there', (t) async {
    SharedPreferences.setMockInitialValues({_key: 'trp_1'});
    go(t, otherApp);
    await t.pumpWidget(phone.app());
    await settle(t);
    await t.pump(const Duration(minutes: 1));
    expect(phone.reads, 0);
    expect(phone.bodies, isEmpty);
    go(t, back);
    await settle(t);
    expect(phone.points, hasLength(1));
    await end(t);
  });

  for (final (status, kept) in const [
    (RideStatus.driverArriving, true),
    (RideStatus.driverWaiting, true),
    (RideStatus.tripStarted, false),
    (RideStatus.cancelledByRider, false),
    (RideStatus.cancelledByDriver, false),
  ]) {
    testWidgets('the ride screen on ${status.name}: the choice is '
        '${kept ? 'kept' : 'forgotten'}', (t) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final trip = 'share-${status.name}';
      SharedPreferences.setMockInitialValues({_key: trip});
      RideSnapshotStore.epoch = 0;
      AppScope.instance.ride
        ..rideId = null
        ..suppressRestore = false
        ..restoreFromBackend(RideStatus.idle)
        ..restoreFromBackend(RideStatus.driverAssigned, id: trip);
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const Scaffold()),
      );
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const WaitingForDriver(
              pickupAddress: 'A',
              destinationAddress: 'B',
              pickupPosition: LatLng(59.3293, 18.0686),
              destinationPosition: LatLng(59.3326, 18.0649),
              rideType: 'Movera',
              price: 259,
              paymentMethod: 'Apple Pay',
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(await saved(), trip);
      final realtime = AppScope.instance.rideRealtime as MockRideRealtime;
      realtime.emit(status);
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(await saved(), kept ? trip : isNull);
      realtime.holdAssignment();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
      realtime.holdAssignment();
    });
  }
}
