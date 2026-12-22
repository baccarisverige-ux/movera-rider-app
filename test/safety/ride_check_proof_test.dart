import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/lifecycle/app_lifecycle.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/ride_check_monitor.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ride Check times, false alarms and texts: PROOF ONLY (owner order
/// 2026-12-22). No code is changed on this branch. "RED" = wrong today, must
/// fail until built. "holds" = already right, must stay so.
const _start = GeoPoint(59.3326, 18.0649);
final _t0 = DateTime.utc(2026, 12, 22, 10);

GeoPoint _at({double north = 0, double east = 0}) => GeoPoint(
  _start.latitude + north / 111195,
  _start.longitude + east / (111195 * 0.51),
);

RideCheckMonitor _monitor(RideCheckTriggerSettings settings) =>
    RideCheckMonitor(
      settings: settings,
      plan: RideCheckPlan(
        pickup: _at(north: -2000),
        destination: _at(north: 9000),
      ),
    )..setPlannedRoute([_at(north: -2000), _at(north: 9000)]);

RideCheckSample _sample(GeoPoint point, int second, {int? eta = 3000}) =>
    RideCheckSample(
      point: point,
      at: _t0.add(Duration(seconds: second)),
      etaSeconds: eta,
    );

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const own = RideCheckTriggerSettings();
  final zone = own.withZoneRideCheck({
    'on': true,
    'stopMinutes': 15,
    'endFarMeters': 5000,
    'offRouteKm': 5,
  });
  final fifteen = zone.copyWith(longStopMinutes: 15);

  group('numbers of the zone', () {
    test('RED: without numbers from the server: 15 min and 5 km', () {
      expect((own.longStopMinutes, own.finishFarFromDropoffKm), (15, 5));
    });
    test('RED: stopMinutes is used', () => expect(zone.longStopMinutes, 15));
    test('RED: offRouteKm is used', () => expect(zone.offRouteKm, 5));
    test('holds: endFarMeters is used', () {
      expect(zone.finishFarFromDropoffKm, 5);
    });
    test('RED: "on: false" stops the own long-stop check', () {
      expect(own.withZoneRideCheck({'on': false}).longStopEnabled, isFalse);
    });
    test('RED: the zone says 15 min, the car stood 3 min: no card', () {
      final monitor = _monitor(zone)..addSample(_sample(_at(), 0));
      expect(monitor.addSample(_sample(_at(), 180)), isNull);
    });
  });

  group('false alarms', () {
    test('RED: no new position while the car was driving (tunnel) is not a '
        'long stop', () {
      final monitor = _monitor(fifteen)
        ..addSample(_sample(_at(), 0))
        ..addSample(_sample(_at(north: 200), 10));
      expect(monitor.checkStill(_t0.add(const Duration(minutes: 17))), isNull);
    });

    test('RED: a traffic jam makes the trip longer, the car never left the '
        'route', () {
      final monitor = _monitor(fifteen);
      RideCheckDetection? hit;
      for (var s = 0; s <= 1000; s += 10) {
        hit ??= monitor.addSample(
          _sample(_at(north: s * 5), s, eta: s < 60 ? 600 : null),
        );
      }
      expect(hit?.trigger, isNot(RideCheckTrigger.offRoute));
    });

    test('holds: one single wrong GPS position is dropped', () {
      final monitor = _monitor(zone)..addSample(_sample(_at(), 0));
      expect(monitor.addSample(_sample(_at(east: 6000), 10)), isNull);
    });
  });

  group('the card after the car drove on', () {
    late RideCheckController rideCheck;
    setUp(() async {
      resetSafetyMockForProcess();
      SafetyStore.resetShared();
      SafetyRepository.resetShared();
      SafetyController.resetShared();
      final safety = SafetyController(
        session: SafetyStore(
          local: PreferencesSafetyLocalDataSource(memoryOnly: true),
          remote: ApiSafetyRemoteDataSource(
            ApiClient(client: InProcessMockClient()),
          ),
        ),
        emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      );
      await safety.load();
      rideCheck = RideCheckController.forSafety(safety);
      RideCheckController.tripMonitoring = true;
      rideCheck.attachTrip(
        const RideCheckTripContext(rideId: 'r1'),
        RideCheckPlan(pickup: _at(north: -2000), destination: _at(north: 9000)),
      );
    });
    tearDown(() {
      rideCheck.dispose();
      RideCheckController.tripMonitoring = false;
    });

    /// Three minutes of normal driving, a position every 10 s.
    Future<void> driveOn(int from) async {
      for (var s = 10; s <= 180; s += 10) {
        rideCheck.addSample('r1', _sample(_at(north: s * 12), from + s));
      }
      await pumpEventQueue();
    }

    test('RED: the app asked (long stop), the car drives on for 3 min: the '
        'card is closed', () async {
      for (var s = 0; s <= 1000; s += 10) {
        rideCheck.addSample('r1', _sample(_at(), s));
      }
      await pumpEventQueue();
      expect(rideCheck.session?.trigger, RideCheckTrigger.longStop);
      await driveOn(1000);
      expect(rideCheck.session, isNull);
    });

    test('RED: the server asked (long stop), the car drives on for 3 min: '
        'the card is closed', () async {
      rideCheck.addSample('r1', _sample(_at(), 0));
      await rideCheck.openServer(
        rideId: 'r1',
        checkId: 'srv_long_stop_1',
        trigger: RideCheckTrigger.longStop,
        askedAt: _t0,
      );
      expect(rideCheck.session?.checkId, 'srv_long_stop_1');
      await driveOn(0);
      expect(rideCheck.session, isNull);
    });
  });

  group('possible crash from GPS (not to be changed)', () {
    /// The car drives at [kmh], then its position freezes and gets a new
    /// time each [gap] seconds.
    bool crashAt(int kmh, int gap) {
      final monitor = _monitor(zone);
      var hit = false;
      for (final (i, step) in const [0, 1, 2, 2, 2].indexed) {
        final found = monitor.addSample(
          _sample(_at(north: step * gap * kmh / 3.6), i * gap),
        );
        hit = hit || found?.trigger == RideCheckTrigger.possibleCrash;
      }
      return hit;
    }

    test('holds: a frozen position with 10 s between positions is no crash, '
        '50 to 140 km/h', () {
      expect([
        for (var kmh = 50; kmh <= 140; kmh += 10)
          if (crashAt(kmh, 10)) kmh,
      ], isEmpty);
    });
  });

  group('text: no minutes, metres, km or percent in the card', () {
    tearDown(() => L10n.use('en'));
    String line(RideCheckTrigger trigger, RideCheckReason reason) {
      final text = rideCheckReasonText(trigger, reason);
      return '${text.before}${text.bold}${text.after}';
    }

    for (final code in const ['en', 'sv', 'fr']) {
      test('RED: $code, measured by the app', () {
        L10n.use(code);
        final lines = [
          line(
            RideCheckTrigger.longStop,
            const RideCheckReason(stoppedMinutes: 16),
          ),
          line(
            RideCheckTrigger.droppedFar,
            const RideCheckReason(distanceMeters: 5400),
          ),
          line(
            RideCheckTrigger.offRoute,
            const RideCheckReason(distanceMeters: 2400),
          ),
          line(
            RideCheckTrigger.offRoute,
            const RideCheckReason(longerPercent: 60),
          ),
          line(RideCheckTrigger.possibleCrash, const RideCheckReason()),
        ];
        expect(lines.where((l) => RegExp(r'\d').hasMatch(l)), isEmpty);
      });
      test('RED: $code, asked by the server (no number comes with it)', () {
        L10n.use(code);
        final lines = [
          for (final trigger in RideCheckTrigger.values)
            line(trigger, const RideCheckReason()),
        ];
        expect(lines.where((l) => RegExp(r'\d').hasMatch(l)), isEmpty);
      });
    }
  });

  group('two old faults (drafts #672 and #673)', () {
    testWidgets('RED #672: the server keeps no such setting, so the Ride '
        'check page shows no switch', (tester) async {
      SafetyStore.resetShared();
      SafetyRepository.resetShared();
      SafetyController.resetShared();
      final controller = SafetyController(
        session: SafetyStore(
          local: PreferencesSafetyLocalDataSource(memoryOnly: true),
          api: ApiClient(
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'items': <Object>[], 'updatedAt': null}),
                200,
                headers: {'content-type': 'application/json'},
              ),
            ),
            env: _live,
          ),
        ),
      );
      await controller.load();
      expect(controller.serverKeepsSettings, isFalse);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RideCheckPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
    });

    test('RED #673: with the live stream down, the app in the background '
        'does not read the trip every 10 s', () {
      fakeAsync((async) {
        var now = _t0;
        var calls = 0;
        final realtime = ApiRideRealtime(
          api: ApiClient(
            client: MockClient((_) async {
              calls++;
              return http.Response(
                jsonEncode({
                  'tripId': 'trp_1',
                  'status': 'searching',
                  'version': 1,
                  'updatedAt': _t0.toIso8601String(),
                }),
                200,
              );
            }),
            env: _live,
          ),
          connection: RealtimeConnection(),
          clock: () => now,
          followStream: false,
        );
        final sub = realtime.subscribe('trp_1').listen((_) {});
        async.flushMicrotasks();
        AppLifecycleObserver().didChangeAppLifecycleState(
          AppLifecycleState.paused,
        );
        async.flushMicrotasks();
        final before = calls;
        now = now.add(const Duration(hours: 1));
        async.elapse(const Duration(hours: 1));
        final background = calls - before;
        sub.cancel();
        realtime.dispose();
        expect(background, lessThanOrEqualTo(61));
      });
    });
  });
}
