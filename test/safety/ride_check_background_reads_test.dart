import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/lifecycle/app_lifecycle.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// #673: in the background the trip is read once a minute instead of every
/// 10 s. Ride Check (contract 0.18.233) must stay right with that: missing
/// positions are never standing time, and a question of the server that came
/// while the app was away shows its card as soon as the app is back.
const _pickup = LatLng(59.3293, 18.0686);
const _destination = LatLng(59.45, 18.0649);
const _ride = 'trp_bg';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final start = DateTime.utc(2026, 12, 22, 9);
  late DateTime now;
  late double lat;
  late DateTime measuredAt;
  late DateTime updatedAt;
  late int version;
  late int sequence;
  late int eta;
  late DateTime etaAt;
  Map<String, Object?>? question;

  /// The rider's own phone has no connection: every read fails.
  var offline = false;
  late RideCheckController rideCheck;
  late ApiRideRealtime live;
  late RideRealtime savedRealtime;
  final observer = AppLifecycleObserver();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    now = start;
    lat = _pickup.latitude + 0.02;
    measuredAt = updatedAt = etaAt = start;
    version = sequence = 5;
    eta = 900;
    question = null;
    offline = false;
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
    SafetyController.sharedForTest = safety;
    rideCheck = RideCheckController(
      service: safety.rideCheck,
      emergency: safety.emergency,
      audio: safety.audio,
      clock: () => now,
    );
    RideCheckController.sharedForTest = rideCheck;
    RideCheckController.tripMonitoring = true;
    savedRealtime = AppScope.instance.rideRealtime;
    live = ApiRideRealtime(
      api: ApiClient(
        client: MockClient((request) async {
          if (offline) throw http.ClientException('no connection');
          if (!request.url.path.endsWith('/trips/$_ride')) {
            return http.Response('{"code":"not_found","message":"no"}', 404);
          }
          return http.Response(
            jsonEncode({
              'tripId': _ride,
              'status': 'in_trip',
              'version': version,
              // Every event of the server raises it, also without a version.
              'sequence': sequence,
              'updatedAt': updatedAt.toIso8601String(),
              // The ETA tick: no new version, no new updatedAt.
              'eta': {'etaSeconds': eta, 'at': etaAt.toIso8601String()},
              'driverLocation': {
                'lat': lat,
                'lng': _pickup.longitude,
                'measuredAt': measuredAt.toIso8601String(),
              },
              'rideCheck': ?question,
            }),
            200,
          );
        }),
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.test.invalid',
          authRequired: false,
        ),
      ),
      connection: RealtimeConnection(),
      clock: () => now,
      followStream: false,
    );
    AppScope.instance.rideRealtime = live;
    AppScope.instance.realtime.markConnected();
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.tripInProgress, id: _ride);
  });

  tearDown(() {
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    AppScope.instance.rideRealtime = savedRealtime;
    live.dispose();
    ServerClock.reset();
    RideCheckController.tripMonitoring = false;
    RideCheckController.sharedForTest = null;
    rideCheck.dispose();
    SafetyController.sharedForTest = null;
  });

  Future<void> pass(WidgetTester tester, Duration time) async {
    for (var s = 0; s < time.inSeconds; s += 5) {
      now = now.add(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
    }
  }

  Future<void> pumpTrip(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(
          home: WaitingForDriver(
            pickupAddress: 'Sveavägen 1',
            destinationAddress: 'Solna centrum',
            pickupPosition: _pickup,
            destinationPosition: _destination,
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Apple Pay',
            driver: MatchedDriver(id: 'drv-1', firstName: 'Ali'),
            rideId: _ride,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('missing positions are never standing time, in the background '
      'and after', (tester) async {
    await pumpTrip(tester);
    // A red light: two positions at the same place.
    await pass(tester, const Duration(seconds: 10));
    measuredAt = updatedAt = now;
    version++;
    sequence++;
    await pass(tester, const Duration(seconds: 15));
    // The driver's phone goes silent; only the time left still changes.
    observer.didChangeAppLifecycleState(AppLifecycleState.paused);
    for (var minute = 0; minute < 20; minute++) {
      eta -= 20;
      etaAt = now;
      sequence++;
      await pass(tester, const Duration(minutes: 1));
      expect(rideCheck.session, isNull, reason: 'minute $minute');
    }
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pass(tester, const Duration(minutes: 1));
    expect(rideCheck.session, isNull);

    // A new position at the same place: the car did stand there.
    measuredAt = updatedAt = now;
    version++;
    sequence++;
    await pass(tester, const Duration(seconds: 15));
    expect(rideCheck.session?.trigger, RideCheckTrigger.longStop);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a question that came while the app was in the background shows '
      'its card on return', (tester) async {
    await pumpTrip(tester);
    await pass(tester, const Duration(seconds: 15));
    observer.didChangeAppLifecycleState(AppLifecycleState.paused);
    await pass(tester, const Duration(seconds: 65));
    sequence++;
    question = {
      'checkId': 'srv_1',
      'trigger': 'off_route',
      'askedAt': DateTime.now().toUtc().toIso8601String(),
      'answerBy': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 2))
          .toIso8601String(),
      'answers': <String, String>{},
    };
    await pass(tester, const Duration(seconds: 10));
    expect(rideCheck.session, isNull, reason: 'read once a minute');

    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    // At once: no 10 s until the next read.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(rideCheck.session?.checkId, 'srv_1');
    expect(find.byType(RideCheckCard), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // L-RIDECHECK-WEB-OFFLINE, the rider app (session G proved: offline the
  // app asks nothing by itself; the server asks when online). Open was: does
  // the server's question reach the rider when her connection comes back?
  testWidgets('a question the server asked while the rider had no '
      'connection shows its card when the connection is back', (tester) async {
    await pumpTrip(tester);
    await pass(tester, const Duration(seconds: 15));
    offline = true;
    await pass(tester, const Duration(seconds: 20));
    sequence++;
    question = {
      'checkId': 'srv_off',
      'trigger': 'long_stop',
      'askedAt': DateTime.now().toUtc().toIso8601String(),
      'answerBy': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 3))
          .toIso8601String(),
      'answers': <String, String>{},
    };
    await pass(tester, const Duration(seconds: 30));
    expect(rideCheck.session, isNull, reason: 'nothing reaches her offline');

    offline = false;
    var waited = Duration.zero;
    while (rideCheck.session == null && waited < const Duration(seconds: 90)) {
      await pass(tester, const Duration(seconds: 5));
      waited += const Duration(seconds: 5);
    }
    expect(rideCheck.session?.checkId, 'srv_off');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(RideCheckCard), findsOneWidget);
    expect(
      waited,
      lessThanOrEqualTo(const Duration(seconds: 60)),
      reason: 'it shows within a minute of the connection coming back',
    );
    await tester.pumpWidget(const SizedBox());
  });
}
