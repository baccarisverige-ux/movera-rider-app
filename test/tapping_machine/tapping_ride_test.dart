import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:movera_rider/app/deferred_screens.dart';

import '../ride_selection/real_fonts.dart';
import 'machine.dart';

const _steps = int.fromEnvironment('TAP_STEPS', defaultValue: 60);

/// The live feed of the ride: the machine says what comes, in any order.
class ScriptedRealtime implements RideRealtime {
  final StreamController<RideRealtimeEvent> _out =
      StreamController<RideRealtimeEvent>.broadcast(sync: true);
  int _seq = 0;

  static const statuses = [
    RideStatus.driverAssigned,
    RideStatus.driverArriving,
    RideStatus.driverWaiting,
    RideStatus.tripStarted,
    RideStatus.tripInProgress,
    RideStatus.approachingDropoff,
    RideStatus.tripCompleted,
    RideStatus.paymentFinalized,
    RideStatus.cancelledByDriver,
    RideStatus.findingDriver,
  ];

  String send(String rideId, Random rnd) {
    final status = statuses[rnd.nextInt(statuses.length)];
    // Now and then an old or repeated number.
    final seq = rnd.nextInt(6) == 0 ? max(1, _seq - rnd.nextInt(3)) : ++_seq;
    final now = DateTime.now().toUtc();
    _out.add(
      RideRealtimeEvent(
        tripId: rideId,
        status: status,
        sequence: seq,
        version: seq,
        occurredAt: now,
        serverTime: now,
        driver: const MatchedDriver(
          id: 'drv_1',
          firstName: 'Sam',
          rating: 4.9,
          vehicleMake: 'Volvo',
          vehicleModel: 'XC40',
          vehicleColor: 'Black',
          plate: 'ABC123',
        ),
        latitude: 59.33 + rnd.nextDouble() / 100,
        longitude: 18.06 + rnd.nextDouble() / 100,
        etaSeconds: rnd.nextInt(600),
        locationAt: now,
      ),
    );
    return 'event ${status.name} #$seq';
  }

  @override
  bool get supportsRiderSignals => false;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => _out.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void researchAfterDriverCancel() {}
  @override
  void dispose() => _out.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late InProcessMockClient server;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The phone's secure store: without it every server call waits for
    // ever in a test, and a busy page looks stuck.
    FlutterSecureStorage.setMockInitialValues({});
    server = InProcessMockClient();
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() {
    L10n.use('en');
    debugDefaultTargetPlatformOverride = null;
  });

  for (final seed in seeds(const [1, 2, 3])) {
    testWidgets('tapping machine through a live ride, seed $seed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final feed = ScriptedRealtime();
      addTearDown(feed.dispose);
      // The app's own ride feed too: every page that follows the ride (on
      // the way, on trip) hears the same events.
      final appFeed = AppScope.instance.rideRealtime;
      AppScope.instance.rideRealtime = feed;
      addTearDown(() => AppScope.instance.rideRealtime = appFeed);
      // Real fonts: the test font draws every letter as a square and makes
      // every text look too wide.
      await tester.runAsync(loadRealFonts);
      // Wallet, Ride history and Chat load on open; loaded now, in real
      // time, so no test inherits a load begun in an earlier one.
      await tester.runAsync(loadDeferredScreens);
      // A new ride id for every ride: the app's ride session outlives a
      // test, and a new id starts a new server ordering (an old ride's
      // version would make this ride's first events look old).
      var rides = 0;
      var rideId = '';
      final m = Machine(tester, seed)
        ..placeholderBase = true
        ..event = (rnd) async => feed.send(rideId, rnd);
      void startRide() {
        rideId = 'tap-ride-$seed-${++rides}';
        server.rides[rideId] = {'id': rideId, 'status': 'searching'};
        AppScope.instance.ride.restoreFromBackend(
          RideStatus.findingDriver,
          id: rideId,
        );
        moveraNavigatorKey.currentState!.push(
          RideStageTransition(
            FindingDrivers(
              pickupAddress: 'Sveavägen 1',
              destinationAddress: 'Hornsgatan 2',
              pickupPosition: const LatLng(59.34, 18.05),
              destinationPosition: const LatLng(59.31, 18.04),
              rideType: 'Movera',
              price: 259,
              paymentMethod: 'Apple Pay',
              realtime: feed,
              controller: FindingDriverController(
                realtime: feed,
                api: ApiClient(client: server),
              ),
            ),
            settings: const RouteSettings(name: AppRoutes.findingDriver),
          ),
        );
      }

      // ignore: avoid_print
      print('tapping machine (ride) seed $seed');
      await tester.pumpWidget(
        m.app(const Scaffold(body: Center(child: Text('home')))),
      );
      startRide();
      await m.settle(10);
      await m.check();
      for (var i = 0; i < _steps; i++) {
        // The ride ended (finished, cancelled): the next ride starts.
        if (m.pages.stack.length == 1) {
          m.steps.add('new ride');
          startRide();
          await m.settle(10);
        }
        await m.step();
        await m.check();
      }
      // ignore: avoid_print
      print(
        'PAGES seed $seed ($rides rides) :: ${m.pages.log.where((l) => l.startsWith('push')).map((l) => l.substring(5)).toSet().join(' ; ')}',
      );
      await tester.pumpWidget(const SizedBox());
      // Let the app's own time limits (up to 60 s) run out after the end.
      await tester.pump(const Duration(seconds: 70));
      // Errors from the last step and the end count too.
      await m.check();
      debugDefaultTargetPlatformOverride = null;
      for (final f in m.faults.entries) {
        // ignore: avoid_print
        print('FAULT seed $seed :: ${f.key}\n${f.value}\n');
      }
      expect(newFaults(m), isEmpty, reason: 'seed $seed');
    });
  }
}
