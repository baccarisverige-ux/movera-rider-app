import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';
import 'package:movera_rider/features/safety/domain/ride_check_monitor.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ride Check times, false alarms and texts (contract 0.18.233).
final _contract =
    jsonDecode(File('contracts/contract.json').readAsStringSync())
        as Map<String, dynamic>;
final _rules =
    (_contract['onTrip'] as Map<String, dynamic>)['rideCheck']
        as Map<String, dynamic>;
final _zoneDefaults = Map<String, Object?>.from(
  (_contract['configDefaults'] as Map)['rideCheck'] as Map,
);

const _start = GeoPoint(59.3326, 18.0649);
final _t0 = DateTime.utc(2026, 12, 22, 10);

GeoPoint _at({double north = 0, double east = 0}) => GeoPoint(
  _start.latitude + north / 111195,
  _start.longitude + east / (111195 * 0.51),
);

final _plan = RideCheckPlan(
  pickup: _at(north: -2000),
  destination: _at(north: 9000),
  stops: [_at(north: 5000)],
);

RideCheckMonitor _monitor(RideCheckTriggerSettings settings) =>
    RideCheckMonitor(settings: settings, plan: _plan)
      ..setPlannedRoute([_at(north: -2000), _at(north: 9000)]);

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
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetSafetyMockForProcess();
    SafetyStore.resetShared();
    SafetyRepository.resetShared();
    SafetyController.resetShared();
    ServerClock.reset();
  });
  tearDown(() {
    ServerClock.reset();
    L10n.use('en');
  });

  /// movera-server: it serves no rider ride-check setting.
  SafetyController liveSafety() => SafetyController(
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
    emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
  );

  SafetyController demoSafety() => SafetyController(
    session: SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
      remote: ApiSafetyRemoteDataSource(
        ApiClient(client: InProcessMockClient()),
      ),
    ),
    emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
  );

  const own = RideCheckTriggerSettings();

  group('the zone decides', () {
    test('no numbers from the server: the contract defaults', () {
      final fromContract = own.withZoneRideCheck(_zoneDefaults);
      expect(own.toJson(), fromContract.toJson());
      expect((own.longStopMinutes, own.finishFarFromDropoffKm), (15, 5));
      expect(own.longerEnabled, isFalse);
    });

    test('its numbers are used', () {
      final zone = own.withZoneRideCheck({
        'stopMinutes': 7,
        'offRouteKm': 3.5,
        'endFarMeters': 20000,
      });
      expect(zone.longStopMinutes, 7);
      expect(zone.offRouteKm, 3.5);
      expect(zone.finishFarFromDropoffKm, 20);
    });

    test('a number outside the contract range reads as the default', () {
      final ranges = (_rules['settings'] as Map)['ranges'] as Map;
      for (final edge in [0, 1]) {
        final step = edge == 0 ? -0.1 : 0.1;
        final zone = own.withZoneRideCheck({
          for (final key in ['stopMinutes', 'offRouteKm', 'endFarMeters'])
            key: ((ranges[key] as List)[edge] as num) + step,
        });
        expect(zone.toJson(), own.toJson());
        final inside = own.withZoneRideCheck({
          for (final key in ['stopMinutes', 'offRouteKm', 'endFarMeters'])
            key: (ranges[key] as List)[edge],
        });
        expect(inside.longStopMinutes, (ranges['stopMinutes'] as List)[edge]);
        expect(inside.offRouteKm, (ranges['offRouteKm'] as List)[edge]);
        expect(
          inside.finishFarFromDropoffKm * 1000,
          (ranges['endFarMeters'] as List)[edge],
        );
      }
    });

    test('each switch stops its own reason; the old names are not read', () {
      bool Function(RideCheckTriggerSettings) of(String key) => switch (key) {
        'farCheckOn' => (s) => s.droppedFarEnabled,
        'stopCheckOn' => (s) => s.longStopEnabled,
        'routeCheckOn' => (s) => s.offRouteEnabled,
        'crashCheckOn' => (s) => s.possibleCrashEnabled,
        _ => (s) => s.longerEnabled,
      };
      for (final key in [
        'farCheckOn',
        'stopCheckOn',
        'routeCheckOn',
        'crashCheckOn',
      ]) {
        expect(of(key)(own.withZoneRideCheck({key: false})), isFalse);
        expect(of(key)(own.withZoneRideCheck({key: true})), isTrue);
      }
      expect(
        own.withZoneRideCheck({'longerCheckOn': true}).longerEnabled,
        isTrue,
      );
      final old = own.withZoneRideCheck({
        'farOn': false,
        'stopOn': false,
        'routeOn': false,
        'crashOn': false,
        'longerOn': true,
      });
      expect(old.toJson(), own.toJson());
    });

    test('"on: false" stops every own check', () {
      final off = own.withZoneRideCheck({'on': false, 'longerCheckOn': true});
      for (final trigger in RideCheckTrigger.values) {
        expect(off.isOn(trigger), isFalse, reason: trigger.name);
      }
      expect(off.longerEnabled, isFalse);
    });

    test('live: numbers and an "off" an older build kept on the phone do '
        'not count', () async {
      final store = SafetyStore(
        local: _KeptByAnOlderBuild(),
        api: ApiClient(
          client: MockClient((_) async => http.Response('{}', 200)),
          env: _live,
        ),
      );
      await store.load();
      final policy = SafetyController(session: store).rideCheckPolicy;
      expect(policy.enabled, isTrue);
      expect(policy.triggers.toJson(), own.toJson());
    });
  });

  group('false alarms', () {
    RideCheckDetection? still(GeoPoint at, {int minutes = 17}) {
      final monitor = _monitor(own);
      RideCheckDetection? hit;
      for (var s = 0; s <= minutes * 60; s += 10) {
        hit ??= monitor.addSample(_sample(at, s));
      }
      return hit;
    }

    test('holds: a stop of 17 minutes is asked, 14 minutes is not', () {
      expect(still(_at())?.trigger, RideCheckTrigger.longStop);
      expect(still(_at(), minutes: 14), isNull);
    });

    test('waiting 250 m from a stop or the drop-off is no long stop', () {
      expect(still(_at(north: 5250)), isNull);
      expect(still(_at(north: 8750)), isNull);
      expect(
        still(_at(north: 5350))?.trigger,
        RideCheckTrigger.longStop,
        reason: 'more than 300 m away',
      );
    });

    test('no new position while the car was driving (tunnel) is not a long '
        'stop', () {
      final monitor = _monitor(own)
        ..addSample(_sample(_at(), 0))
        ..addSample(_sample(_at(north: 200), 10));
      expect(monitor.checkStill(), isNull);
      // 20 km/h with a position every 3 s: 17 m each time.
      final slow = _monitor(own);
      for (var i = 0; i < 20; i++) {
        slow.addSample(_sample(_at(north: i * 17), i * 3));
      }
      expect(slow.checkStill(), isNull);
    });

    test('standing time ends at the newest position: it never grows on the '
        'clock alone', () {
      // A red light, then the phone loses the network and the car drives on.
      final monitor = _monitor(own)
        ..addSample(_sample(_at(), 0))
        ..addSample(_sample(_at(north: 200), 10))
        ..addSample(_sample(_at(north: 205), 20));
      for (var minute = 1; minute <= 30; minute++) {
        // The same position with the same time comes again.
        expect(monitor.addSample(_sample(_at(north: 205), 20)), isNull);
        expect(monitor.checkStill(), isNull);
      }
      // A new position at the same place: it did stand there.
      expect(
        monitor.addSample(_sample(_at(north: 205), 31 * 60))?.trigger,
        RideCheckTrigger.longStop,
      );
    });

    test('off route needs two positions in a row, 10 s apart', () {
      final monitor = _monitor(own)..addSample(_sample(_at(), 0));
      // 2.5 km east in 60 s: driving, not a GPS jump.
      expect(monitor.addSample(_sample(_at(east: 2500), 60)), isNull);
      expect(monitor.addSample(_sample(_at(east: 2520), 65)), isNull);
      expect(
        monitor.addSample(_sample(_at(east: 2540), 70))?.trigger,
        RideCheckTrigger.offRoute,
      );
      final back = _monitor(own)..addSample(_sample(_at(), 0));
      expect(back.addSample(_sample(_at(east: 2500), 60)), isNull);
      expect(back.addSample(_sample(_at(east: 500), 120)), isNull);
      expect(back.addSample(_sample(_at(east: 2500), 180)), isNull);
    });

    test('a traffic jam makes the trip longer: asked only when Movera turned '
        'that check on', () {
      RideCheckDetection? jam(RideCheckTriggerSettings settings) {
        final monitor = _monitor(settings);
        RideCheckDetection? hit;
        for (var s = 0; s <= 1000; s += 10) {
          hit ??= monitor.addSample(
            _sample(_at(north: s * 4), s, eta: s < 60 ? 600 : null),
          );
        }
        return hit;
      }

      expect(jam(own), isNull);
      final on = own.withZoneRideCheck({
        'longerCheckOn': true,
        'routeCheckOn': false,
      });
      expect(jam(on)?.reason.longerPercent, isNotNull);
    });

    test('the end of the ride: 1 km more for each minute the position is '
        'old', () {
      bool asks(double meters, int seconds) =>
          _monitor(own).tripEnded(
            _at(north: 9000 + meters),
            age: Duration(seconds: seconds),
          ) !=
          null;
      expect(asks(4900, 0), isFalse);
      expect(asks(5200, 0), isTrue);
      expect(asks(7900, 180), isFalse);
      expect(asks(8300, 180), isTrue);
    });

    test('the end of the ride: an old position takes off at most 5 km '
        '(as the server and the driver app, job 31)', () {
      bool asks(double meters, int seconds) =>
          _monitor(own).tripEnded(
            _at(north: 9000 + meters),
            age: Duration(seconds: seconds),
          ) !=
          null;
      // Admin's 5 km + 5 km for 5 minutes: the most an old position adds.
      expect(asks(9900, 300), isFalse);
      expect(asks(10200, 300), isTrue);
      // Ten minutes old: still only 5 km more, not 10.
      expect(asks(10200, 600), isTrue);
      expect(asks(14000, 600), isTrue);
      // An hour old: the same 10 km in all.
      expect(asks(10200, 3600), isTrue);
    });
  });

  group("the server's question", () {
    late RideCheckController rideCheck;
    setUp(() async {
      final safety = demoSafety();
      await safety.load();
      rideCheck = RideCheckController.forSafety(safety);
      RideCheckController.tripMonitoring = true;
      rideCheck.attachTrip(const RideCheckTripContext(rideId: 'r1'), _plan);
    });
    tearDown(() {
      rideCheck.dispose();
      RideCheckController.tripMonitoring = false;
    });

    TripRideCheck question(
      String id, {
      String trigger = 'long_stop',
      Duration left = const Duration(minutes: 2),
      String? rider,
      bool alerted = false,
      DateTime? serverNow,
    }) {
      final now = (serverNow ?? DateTime.now()).toUtc();
      return TripRideCheck.fromWire({
        'checkId': id,
        'trigger': trigger,
        'askedAt': now.toIso8601String(),
        'answerBy': now.add(left).toIso8601String(),
        'answers': {'rider': ?rider},
        if (alerted) 'alertedAt': now.toIso8601String(),
      })!;
    }

    Future<void> ownCard() async {
      await rideCheck.open(RideCheckTrigger.offRoute, rideId: 'r1');
      expect(rideCheck.session?.checkId, startsWith('rc_'));
    }

    test('that comes while another card is open is shown when that card is '
        'answered, also when the server says nothing new', () async {
      await ownCard();
      rideCheck.serverAsked('r1', question('srv_1'));
      expect(rideCheck.session?.checkId, startsWith('rc_'));
      var gone = false;
      rideCheck.addListener(() => gone |= !rideCheck.blocks('r1'));
      rideCheck.imOk();
      expect(rideCheck.session?.checkId, 'srv_1');
      expect(gone, isFalse, reason: 'the trip screen must not leave between');
      rideCheck.imOk();
      expect(rideCheck.session, isNull);
      rideCheck.serverAsked('r1', question('srv_1'));
      expect(rideCheck.session, isNull, reason: 'answered');
    });

    test('for a long stop opens the card also when the positions stopped: '
        'the app itself asked nothing', () async {
      RideCheckController.tripMonitoring = true;
      for (var minute = 0; minute < 16; minute++) {
        rideCheck
          ..addSample('r1', _sample(_at(), 0))
          ..checkStill('r1');
      }
      await pumpEventQueue();
      expect(rideCheck.session, isNull);
      rideCheck.serverAsked('r1', question('srv_1'));
      expect(rideCheck.session?.checkId, 'srv_1');
      expect(rideCheck.session?.trigger, RideCheckTrigger.longStop);
    });

    test('is not shown late: answered elsewhere, alerted or out of '
        'time', () async {
      await ownCard();
      rideCheck
        ..serverAsked('r1', question('srv_a'))
        ..serverAsked('r1', question('srv_a', rider: 'ok'));
      rideCheck.imOk();
      expect(rideCheck.session, isNull);
      rideCheck
        ..serverAsked('r1', question('srv_b', alerted: true))
        ..serverAsked('r1', question('srv_c', left: Duration.zero))
        ..serverAsked('r1', null);
      expect(rideCheck.session, isNull);
    });

    test('of another ride does not wait for this one', () async {
      await ownCard();
      rideCheck.serverAsked('r1', question('srv_1'));
      rideCheck.attachTrip(const RideCheckTripContext(rideId: 'r2'), _plan);
      expect(rideCheck.session, isNull);
      await rideCheck.open(RideCheckTrigger.longStop, rideId: 'r2');
      rideCheck.imOk();
      expect(rideCheck.session, isNull);
    });

    for (final (name, off) in [
      ('5 min fast', const Duration(minutes: -5)),
      ('5 min slow', const Duration(minutes: 5)),
    ]) {
      test('a phone clock $name: the card opens, and an old question does '
          'not', () {
        final server = DateTime.now().add(off);
        ServerClock.observeDateHeader(HttpDate.format(server.toUtc()));
        rideCheck.serverAsked(
          'r1',
          question(
            'srv_old',
            serverNow: server.subtract(const Duration(minutes: 3)),
          ),
        );
        expect(rideCheck.session, isNull);
        rideCheck.serverAsked('r1', question('srv_now', serverNow: server));
        expect(rideCheck.session?.checkId, 'srv_now');
      });
    }
  });

  group('the trip read without a stream', () {
    final start = DateTime.utc(2026, 12, 22, 9);
    late Map<String, Object?> trip;
    late DateTime now;
    late ApiRideRealtime realtime;
    late List<RideRealtimeEvent> events;

    setUp(() {
      now = start;
      trip = {
        'tripId': 'trp_1',
        'status': 'in_trip',
        'version': 5,
        'updatedAt': start.toIso8601String(),
        'driverLocation': {
          'lat': 59.33,
          'lng': 18.06,
          'measuredAt': start.toIso8601String(),
        },
      };
      realtime = ApiRideRealtime(
        api: ApiClient(
          client: MockClient((_) async => http.Response(jsonEncode(trip), 200)),
          env: _live,
        ),
        connection: RealtimeConnection(),
        clock: () => now,
        followStream: false,
        pollInterval: const Duration(days: 1),
      );
      addTearDown(realtime.dispose);
      events = [];
    });

    test('a position read again keeps its time: only the time left changed '
        '(contract 0.18.233: an old position is no standing time)', () async {
      final sub = realtime.subscribe('trp_1').listen(events.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(events.single.locationAt, start);
      for (var minute = 1; minute <= 16; minute++) {
        now = start.add(Duration(minutes: minute));
        trip['eta'] = {'etaSeconds': 900, 'at': now.toIso8601String()};
        await realtime.reconnectAndResync('trp_1');
        await pumpEventQueue();
      }
      expect(events, hasLength(17));
      expect(events.last.locationAt, start);
      // A new position of the car has its own time.
      final later = now.toIso8601String();
      trip['updatedAt'] = later;
      (trip['driverLocation']! as Map)['measuredAt'] = later;
      await realtime.reconnectAndResync('trp_1');
      await pumpEventQueue();
      expect(events.last.locationAt, now);
    });

    test('a question is news also when nothing else of the trip changed (the '
        'server asks without a new version)', () async {
      final sub = realtime.subscribe('trp_1').listen(events.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      trip['rideCheck'] = {'checkId': 'srv_1', 'trigger': 'long_stop'};
      await realtime.reconnectAndResync('trp_1');
      await pumpEventQueue();
      expect(events, hasLength(2));
      expect(events.last.payload['rideCheck'], trip['rideCheck']);
      // The same again is a repeat.
      await realtime.reconnectAndResync('trp_1');
      await pumpEventQueue();
      expect(events, hasLength(2));
    });
  });

  testWidgets("the server's question opens over the ride summary, also when "
      'only the summary is up (the trip ended while the app was closed)', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final safety = demoSafety();
    await safety.load();
    final rideCheck = RideCheckController.forSafety(safety);
    RideCheckController.sharedForTest = rideCheck;
    final now = DateTime.now().toUtc();
    final realtime = ApiRideRealtime(
      api: ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'tripId': 'trp_1',
              'status': 'completed',
              'version': 12,
              'updatedAt': now.toIso8601String(),
              'rideCheck': {
                'checkId': 'srv_far',
                'trigger': 'dropped_far',
                'askedAt': now.toIso8601String(),
                'answerBy': now
                    .add(const Duration(minutes: 2))
                    .toIso8601String(),
                'answers': <String, String>{},
              },
            }),
            200,
          ),
        ),
        env: _live,
      ),
      connection: RealtimeConnection(),
      followStream: false,
    );
    addTearDown(() {
      realtime.dispose();
      RideCheckController.sharedForTest = null;
      rideCheck.dispose();
    });
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(1200, 2400),
        builder: (_, _) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RideCompleted(
            status: RideStatus.tripCompleted,
            rideId: 'trp_1',
            realtime: realtime,
            persistOnDemandState: false,
            showConnectionBanner: false,
            receiptLoader: (_) async => null,
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(rideCheck.sessionFor('trp_1')?.checkId, 'srv_far');
    expect(find.byType(RideCheckCard), findsOneWidget);
    expect(
      find.text('The ride ended far from the destination.', findRichText: true),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  group('texts', () {
    Map<String, dynamic> words(String key) => {
      ...(_rules['texts'] as Map<String, dynamic>)[key] as Map<String, dynamic>,
      ...((_rules['textsRider'] as Map<String, dynamic>)[key] as Map? ?? {}),
    };
    String line(RideCheckTrigger trigger, RideCheckReason reason) {
      final text = rideCheckReasonText(trigger, reason);
      return '${text.before}${text.bold}${text.after}';
    }

    for (final code in const ['en', 'sv', 'fr']) {
      test('$code: the card says what the contract says', () {
        L10n.use(code);
        expect(L10n.current.rcIsEverythingOk, words('title')[code]);
        expect(L10n.current.rcImOk, words('ok')[code]);
        for (final trigger in [
          RideCheckTrigger.longStop,
          RideCheckTrigger.offRoute,
          RideCheckTrigger.droppedFar,
        ]) {
          for (final reason in const [
            RideCheckReason(),
            RideCheckReason(
              distanceMeters: 5400,
              stoppedMinutes: 16,
              destinationLabel: 'Solna centrum 4',
              place: 'E4',
            ),
          ]) {
            expect(line(trigger, reason), words(trigger.wire)[code]);
          }
        }
        for (final other in [
          line(
            RideCheckTrigger.offRoute,
            const RideCheckReason(longerPercent: 60),
          ),
          line(RideCheckTrigger.possibleCrash, const RideCheckReason()),
        ]) {
          expect(other, isNot(contains(RegExp(r'\d|%'))));
        }
      });
    }

    Future<void> showPage(
      WidgetTester tester,
      SafetyController safety,
      String code,
    ) async {
      tester.view
        ..physicalSize = const Size(1200, 6000)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      L10n.use(code);
      await safety.load();
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RideCheckPage(controller: safety),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final code in const ['en', 'sv', 'fr']) {
      testWidgets('$code: the Ride check page has no number but 112, promises '
          'no crash check, and live has no switch', (tester) async {
        await showPage(tester, liveSafety(), code);
        final all = [
          for (final text in tester.widgetList<Text>(find.byType(Text)))
            text.data ?? '',
        ].join('\n');
        expect(all, contains(L10n.current.rcTriggerLongStop));
        expect(all.replaceAll('112', ''), isNot(contains(RegExp(r'\d|%'))));
        expect(all, isNot(contains(L10n.current.rcTriggerPossibleCrash)));
        expect(all, isNot(contains(L10n.current.rcCrashBody)));
        // Draft #672: movera-server keeps no such setting.
        expect(find.byType(Switch), findsNothing);
        expect(find.text(L10n.current.rcAlertsToggle), findsNothing);
      });
    }

    testWidgets('demo keeps the switch, and it works', (tester) async {
      final safety = demoSafety();
      await showPage(tester, safety, 'en');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(safety.rideCheckPolicy.enabled, isFalse);
    });
  });
}

class _KeptByAnOlderBuild extends PreferencesSafetyLocalDataSource {
  _KeptByAnOlderBuild() : super(memoryOnly: true);

  @override
  Future<SafetyCache> load() async => SafetyCache(
    rideCheck: const RideCheckPolicy(
      enabled: false,
      triggers: RideCheckTriggerSettings(longStopMinutes: 2),
    ),
  );
}
