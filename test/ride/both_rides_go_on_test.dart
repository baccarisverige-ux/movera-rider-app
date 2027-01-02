// Owner 2 Jan 2027, "Both go on": a rider has a ride now and the search of his
// booked ride begins. Nobody cancels anything: the live ride shows first, the
// booked ride after it, and no ride is lost. The stand-in server names the
// live ride first, as the real one does (`GET /rider/trips/active`).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/rider_trip_watch.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart' show useBlankMaps;

const _over = {'completed', 'cancelled_by_driver', 'cancelled_by_rider'};

class _Server {
  final trips = <String, Map<String, Object?>>{};
  final cancels = <String>[];

  void add(String id, String kind, String status) => trips[id] = {
    'tripId': id,
    'kind': kind,
    'status': status,
    'version': 6,
    'createdAt': '2027-01-02T09:00:00Z',
    'updatedAt': '2027-01-02T09:10:00Z',
    if (kind == 'scheduled') 'scheduledAt': '2027-01-02T09:20:00Z',
    'categoryId': 'economy',
    'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
    'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': '$kind street'},
    'stops': <Object>[],
    'fare': {'amountMinor': 9500, 'currency': 'SEK'},
    'fareLines': <Object>[],
    'paymentMethod': 'cash',
    if (status != 'searching') 'driver': {'driverId': 'd1', 'firstName': 'Ali'},
  };

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> call(http.Request r) async {
    final path = r.url.path;
    if (path.endsWith('/cancel')) cancels.add(path);
    if (path == '/api/v1/rider/trips/active') {
      final open = trips.values.where((t) => !_over.contains(t['status']));
      final trip =
          open.where((t) => t['kind'] == 'live').firstOrNull ??
          open.firstOrNull;
      return trip == null ? http.Response('', 204) : _json(trip);
    }
    if (path == '/api/v1/rider/trips') {
      return _json({
        'items': [
          for (final t in trips.values)
            if (t['kind'] == 'scheduled') t,
        ],
      });
    }
    final id = r.url.pathSegments.firstWhere(
      trips.containsKey,
      orElse: () => '',
    );
    return _json(trips[id] ?? {});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _Server server;
  late ApiActiveTripRepository active;
  late ReservationController booked;
  late RideRestoreCoordinator restore;
  late RiderTripWatch watch;
  final replaced = <Widget>[];
  var n = 0;
  late String live;
  late String later;

  setUp(() {
    n++;
    live = 'trp_live_$n';
    later = 'trp_later_$n';
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
    useBlankMaps();
    replaced.clear();
    server = _Server();
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(server.call),
    );
    active = ApiActiveTripRepository(api: api);
    booked = ReservationController(store: ApiReservationRepository(api: api));
    debugNotificationReservations = booked;
    restore =
        RideRestoreCoordinator(
            resync: (_) async {},
            authRequired: () => false,
            serverActiveTrip: active.fetchActive,
          )
          ..debugAtRoot = (() => true)
          ..onReplaceRoot = replaced.add;
    // As the app's own, on this coordinator.
    watch = RiderTripWatch(
      showsHome: () => restore.showing == RestoredSurface.home,
      adopt: () async => restore.resumeIfNeeded(),
      bookedOnTheWay: () async => false,
      refreshBooked: booked.refresh,
      hasBooked: () => booked.upcoming().isNotEmpty,
    );
    addTearDown(() {
      debugNotificationReservations = null;
      booked.dispose();
      watch.stop();
    });
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });

  Future<void> nothingCancelled() async {
    expect(server.cancels, isEmpty);
    expect(await PendingCancelStore.all(), isEmpty);
  }

  /// The live ride is on screen when the booked ride's search begins.
  Future<void> liveOnScreen(String status) async {
    server.add(live, 'live', 'driver_to_pickup');
    await watch.check();
    expect(replaced.single, isA<WaitingForDriver>());
    expect(AppScope.instance.ride.rideId, live);
    server.add(later, 'scheduled', status);
  }

  const states = {
    'searching': RideStatus.findingDriver,
    'driver_to_pickup': RideStatus.driverArriving,
    'arrived': RideStatus.driverWaiting,
    'rider_onboard': RideStatus.tripStarted,
  };

  for (final MapEntry(key: status, value: stage) in states.entries) {
    test('both go, the booked ride is $status: the live ride stays on '
        'screen', () async {
      await liveOnScreen(status);
      for (var i = 0; i < 3; i++) {
        watch.onConfigEvent({'kind': 'rider_trip_changed'});
        await pumpEventQueue();
        await restore.resumeIfNeeded();
      }
      expect(replaced, hasLength(1));
      expect(AppScope.instance.ride.rideId, live);
      expect((await RideSnapshotStore.read())?.rideId, live);
      await nothingCancelled();
    });

    test('the app starts again while both go, the booked ride is $status: '
        'the live ride opens', () async {
      await liveOnScreen(status);
      await RideSnapshotStore.clear();
      restore
        ..showing = RestoredSurface.home
        ..debugNewStart();
      expect(await restore.root(), isA<WaitingForDriver>());
      expect(AppScope.instance.ride.rideId, live);
      await nothingCancelled();
    });

    for (final end in ['completed', 'cancelled_by_driver']) {
      test('the live ride is over ($end), the booked ride is $status: its '
          'page comes, as it is now', () async {
        await liveOnScreen(status);
        server.trips[live]!['status'] = end;
        // What its page does when the rider leaves it.
        AppScope.instance.ride.suppressRestore = true;
        restore.goHome(replaceRoot: false);
        await pumpEventQueue();
        await watch.check();
        expect(replaced, hasLength(2));
        expect(
          replaced.last,
          stage == RideStatus.findingDriver
              ? isA<FindingDrivers>()
              : isA<WaitingForDriver>(),
        );
        final saved = await RideSnapshotStore.read();
        expect(saved?.rideId, later);
        expect(saved?.status, stage);
        expect(AppScope.instance.ride.rideId, later);
        await nothingCancelled();
      });
    }
  }

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: page,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> run(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// The booked ride is on screen: its own page while a driver is searched,
  /// its live page (its own feed, its own id) once a driver has it.
  void bookedRideShows(WidgetTester t, String status) {
    if (status == 'searching') {
      final page = find.byType(UpcomingReservationPage);
      expect(t.widget<UpcomingReservationPage>(page).reservationId, later);
      return;
    }
    final page = find.byType(WaitingForDriver);
    expect(t.widget<WaitingForDriver>(page).rideId, later);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    // The demo's driver stops driving.
    (AppScope.instance.rideRealtime as MockRideRealtime).cancelRide();
    await t.pump(const Duration(seconds: 15));
  }

  for (final status in states.keys) {
    testWidgets('the push of the booked ride ($status) while the live ride is '
        'on screen: the booked ride opens over it, never "ended"', (t) async {
      await t.runAsync(() => liveOnScreen(status));
      await show(t, replaced.single);
      final tap = openRideFromPush(
        later,
        rides: () => const Scaffold(body: Text('RIDES')),
      );
      await run(t);
      expect(await tap, isTrue);
      expect(find.text(L10n.current.notificationRideEnded), findsNothing);
      expect(find.text('RIDES'), findsNothing);
      bookedRideShows(t, status);
      // The live ride is under it, as it was.
      bool isLive(Widget w) => w is WaitingForDriver && w.rideId == null;
      expect(
        find.byWidgetPredicate(isLive, skipOffstage: false),
        findsOneWidget,
      );
      expect(AppScope.instance.ride.rideId, live);
      expect((await RideSnapshotStore.read())?.rideId, live);
      await nothingCancelled();
      moveraNavigatorKey.currentState!.popUntil((route) => route.isFirst);
      await run(t);
      expect(find.byWidgetPredicate(isLive), findsOneWidget);
      expect((await RideSnapshotStore.read())?.rideId, live);
      await close(t);
    });

    testWidgets('meanwhile the booked ride ($status) is in Rides', (t) async {
      await t.runAsync(() async {
        await liveOnScreen(status);
        await booked.refresh(now: true);
      });
      await show(
        t,
        RideHistory(reservations: booked, onDemandReader: () async => []),
      );
      await run(t);
      final row = find.textContaining('scheduled street');
      expect(row, findsWidgets);
      await t.tap(row.first);
      await run(t);
      bookedRideShows(t, status);
      await close(t);
    });
  }
}
