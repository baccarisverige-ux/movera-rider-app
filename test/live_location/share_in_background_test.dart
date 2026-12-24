// LOC-7B, the owner's decision (Rules ANSWERS-B 12:41 UTC, PLAN.md step 5,
// option B): the rider's place also while the app is in the BACKGROUND or
// the phone is locked. Only when sharing is on for the ride, only from
// accept to pickup; it stops by itself at pickup, cancel, end, sign-out,
// sharing off, and after a hard time limit when the ride's state is not
// known. This replaces decision 274's "while the app is away nothing
// changes: no GPS, no sending" (share_comes_back_test).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

class _Phone {
  final bodies = <Map<String, Object?>>[];
  int reads = 0;
  bool fixOk = true;
  bool allowed = true;
  double lat = 59.3310;

  /// The server refuses with this reason.
  String? refuse;

  /// The server answers this status with no body (401: signed out
  /// elsewhere); null: as [refuse] or 200.
  int? status;

  /// No network: every call fails.
  bool offline = false;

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
      if (offline) throw const SocketException('offline');
      bodies.add({...body, 'path': r.url.path});
      if (status case final code?) {
        return http.Response(
          jsonEncode({'code': 'unauthorized'}),
          code,
          headers: {'content-type': 'application/json'},
        );
      }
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final toggle = find.byKey(const Key('share-location-switch'));
  late _Phone phone;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = _Phone();
    // LOC-6c: the trip was read from the server (an own ride).
    GuestNames.instance.clearForTest();
    GuestNames.instance.readTrip({'tripId': 'trp_1'});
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
  const locked = [AppLifecycleState.inactive, AppLifecycleState.hidden];

  bool on(WidgetTester t) => t.widget<Switch>(toggle).value;
  List<Object?> offs() => [
    for (final b in phone.bodies)
      if (b['sharing'] == false) b,
  ];

  Future<void> shared(WidgetTester t, {Key? key}) async {
    await t.pumpWidget(phone.app(key: key));
    await settle(t);
    await t.tap(toggle);
    await settle(t);
    expect(on(t), isTrue);
    expect(phone.points, hasLength(1));
  }

  Future<void> wait(WidgetTester t, Duration d) async {
    // Step by the send interval (8 s), as the phone's clock goes.
    var left = d;
    const step = Duration(seconds: 8);
    while (left > Duration.zero) {
      final s = left < step ? left : step;
      await t.pump(s);
      await settle(t);
      left -= s;
    }
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    go(t, const [AppLifecycleState.resumed]);
    await settle(t);
  }

  for (final (name, away) in [
    ('another app', otherApp),
    ('a locked phone', locked),
  ]) {
    testWidgets('$name: sharing stays on and the place keeps going to the '
        'driver, fresh each time; back in front it simply goes on', (t) async {
      await shared(t);
      go(t, away);
      await settle(t);
      expect(on(t), isTrue);
      expect(offs(), isEmpty, reason: 'sharing was switched off');
      phone.lat = 59.3350;
      await wait(t, const Duration(minutes: 1));
      final whileAway = phone.points.skip(1).toList();
      expect(whileAway, isNotEmpty, reason: 'nothing sent while away');
      expect(whileAway.last['lat'], 59.3350, reason: 'an old place was sent');
      go(t, const [AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await settle(t);
      expect(on(t), isTrue);
      expect(offs(), isEmpty);
      await end(t);
    });
  }

  testWidgets('away, then the rider is picked up: sending stops and the '
      'driver is told', (t) async {
    const key = Key('tools');
    await shared(t, key: key);
    go(t, otherApp);
    await settle(t);
    await wait(t, const Duration(seconds: 20));
    expect(phone.points.length, greaterThan(1));
    // The ride screen moves on (picked up): no longer "driver coming".
    await t.pumpWidget(phone.app(key: key, phase: AdjustPickupPhase.searching));
    await settle(t);
    expect(offs(), hasLength(1));
    final sent = phone.points.length;
    await wait(t, const Duration(minutes: 1));
    expect(phone.points, hasLength(sent));
    await end(t);
  });

  testWidgets('away, then the ride is cancelled or ends (the ride screen '
      'closes): sending stops', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    await wait(t, const Duration(seconds: 20));
    expect(phone.points.length, greaterThan(1));
    await t.pumpWidget(const SizedBox());
    await settle(t);
    expect(offs(), hasLength(1));
    final sent = phone.points.length;
    await wait(t, const Duration(minutes: 1));
    expect(phone.points, hasLength(sent));
    go(t, const [AppLifecycleState.resumed]);
    await settle(t);
  });

  testWidgets('away, the server says the ride is no longer before pickup '
      '(409 live_location_not_active): sending stops', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    await wait(t, const Duration(seconds: 20));
    expect(phone.points.length, greaterThan(1));
    phone.refuse = 'live_location_not_active';
    await wait(t, const Duration(seconds: 16));
    final sent = phone.bodies.length;
    await wait(t, const Duration(minutes: 1));
    expect(phone.bodies, hasLength(sent));
    expect(on(t), isFalse);
    await end(t);
  });

  testWidgets('away, signed out elsewhere (401): sending stops at once', (
    t,
  ) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    await wait(t, const Duration(seconds: 20));
    expect(phone.points.length, greaterThan(1));
    phone.status = 401;
    await wait(t, const Duration(seconds: 16));
    final sent = phone.bodies.length;
    await wait(t, const Duration(minutes: 1));
    expect(phone.bodies, hasLength(sent));
    expect(on(t), isFalse);
    await end(t);
  });

  testWidgets('away and the ride\'s state is not known (no answer from the '
      'server): it goes on for a while, then stops by itself', (t) async {
    await shared(t);
    go(t, otherApp);
    await settle(t);
    await wait(t, const Duration(seconds: 20));
    final before = phone.points.length;
    expect(before, greaterThan(1));
    phone.offline = true;
    await wait(t, const Duration(minutes: 4));
    expect(on(t), isTrue, reason: 'stopped too early');
    await wait(t, const Duration(minutes: 2));
    expect(on(t), isFalse, reason: 'still on with no answer for 6 minutes');
    phone.offline = false;
    final sent = phone.bodies.length;
    await wait(t, const Duration(minutes: 1));
    expect(phone.bodies, hasLength(sent));
    await end(t);
  });

  testWidgets('switch off: going away reads nothing and sends nothing (as '
      'today)', (t) async {
    await t.pumpWidget(phone.app());
    await settle(t);
    go(t, otherApp);
    await settle(t);
    final reads = phone.reads;
    await wait(t, const Duration(minutes: 2));
    expect(phone.bodies, isEmpty);
    expect(phone.reads, reads);
    await end(t);
  });
}
