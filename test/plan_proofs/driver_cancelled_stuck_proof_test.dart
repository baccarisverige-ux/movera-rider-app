import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_cancelled_notice.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// PROOF (audits/driver-cancel-stuck-2026-12-01.md in the Rules repo): the
/// driver cancels before pickup, the server says `searching` without a
/// driver, and the rider must leave "Driver found".
///
/// The two real screens and the real transport run against a stand-in
/// server. Tests marked "FAULT" are red on main c2be713c; the others are
/// controls and rules the fix must keep.
const _ride = 'trp_proof';
const _ali = {'driverId': 'drv-ali', 'firstName': 'Ali'};
const _sara = {'driverId': 'drv-sara', 'firstName': 'Sara'};

/// The stand-in server: one trip, `GET /trips/{id}` and its event stream.
class _Server extends http.BaseClient {
  int version = 3;
  String status = 'searching';
  Map<String, Object?>? driver;
  bool offline = false;

  /// Reads fail while the streams work: a replay comes before any read.
  bool failReads = false;

  /// A booked ride (its projection is `scheduled` with a pickup time).
  bool booked = false;

  /// Who gave the ride back, as `cancellation.actor`.
  String? givenBackBy;

  /// Over the stream limit: the trip stream is refused, reads still answer.
  bool refuseStreams = false;
  int reads = 0;
  int opened = 0;
  int openNow = 0;
  int mostOpen = 0;
  final List<StreamController<List<int>>> _streams = [];

  Map<String, Object?> get projection => {
    'tripId': _ride,
    'status': status,
    'version': version,
    'sequence': version,
    'updatedAt': DateTime.utc(2026, 12, 22, 9, version).toIso8601String(),
    'driver': driver,
    if (booked) 'kind': 'scheduled',
    if (booked) 'scheduledAt': '2026-12-22T12:00:00.000Z',
    if (givenBackBy != null) 'cancellation': {'actor': givenBackBy},
    'fare': {'amountMinor': 14900, 'currency': 'SEK'},
    'pickup': {'address': 'Pickup', 'lat': 59.1955, 'lng': 17.6165},
  };

  /// Every event so far; a stream replays those after `?after=n`, or all of
  /// them on a first open.
  final List<({int sequence, String frame})> _log = [];

  /// Moves the trip on. [tell] sends the event on the open streams.
  void change(
    String to, {
    Map<String, Object?>? by,
    required String kind,
    bool tell = true,
  }) {
    version += 1;
    status = to;
    driver = by;
    final frame = _frame(kind);
    _log.add((sequence: version, frame: frame));
    if (!tell) return;
    for (final s in _streams) {
      s.add(utf8.encode(frame));
    }
  }

  /// The phone loses the network: open streams end, calls fail.
  void goOffline() {
    offline = true;
    for (final s in List.of(_streams)) {
      unawaited(s.close());
    }
  }

  String _frame(String kind) {
    final event = jsonEncode({
      'eventId': 'evt_$version',
      'tripId': _ride,
      'sequence': version,
      'version': version,
      'kind': kind,
      'occurredAt': projection['updatedAt'],
      'serverTime': projection['updatedAt'],
      'projection': projection,
    });
    return 'id: $version\nevent: $kind\ndata: $event\n\n';
  }

  void accepted(Map<String, Object?> by, {bool tell = true}) =>
      change('driver_to_pickup', by: by, kind: 'driver_accepted', tell: tell);

  void driverCancels({bool tell = true}) =>
      change('searching', kind: 'driver_cancelled', tell: tell);

  void adminMoves({bool tell = true}) {
    givenBackBy = 'admin';
    change('searching', kind: 'trip_projection', tell: tell);
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw http.ClientException('offline');
    final path = request.url.path;
    if (path.endsWith('/trips/$_ride/events')) {
      if (refuseStreams) {
        return _json(503, {'code': 'too_many_streams'});
      }
      opened += 1;
      openNow += 1;
      if (openNow > mostOpen) mostOpen = openNow;
      late final StreamController<List<int>> lines;
      lines = StreamController<List<int>>(
        onCancel: () {
          openNow -= 1;
          _streams.remove(lines);
        },
      );
      _streams.add(lines);
      final after = int.tryParse(request.url.queryParameters['after'] ?? '');
      for (final e in _log) {
        if (e.sequence > (after ?? 0)) {
          lines.add(utf8.encode(e.frame));
        }
      }
      return http.StreamedResponse(lines.stream, 200);
    }
    if (path.endsWith('/$_ride')) {
      if (failReads) throw http.ClientException('read failed');
      reads += 1;
      return _json(200, projection);
    }
    return _json(404, {
      'code': 'not_found',
      'message': 'no',
      'requestId': 'r',
      'retryable': false,
    });
  }

  static http.StreamedResponse _json(int status, Object body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

class _Location extends SearchingRiderLocation {
  @override
  Future<GeoPoint?> current() async => null;
  @override
  Future<GeoPoint?> request() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const live = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://x.invalid',
  );
  late GoogleMapsFlutterPlatform previous;
  late _Server server;
  late ApiClient api;
  late ApiRideRealtime realtime;
  late DateTime now;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    previous = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..status = RideStatus.idle;
    now = DateTime.now();
    server = _Server();
    api = ApiClient(client: server, env: live);
    realtime = ApiRideRealtime(
      api: api,
      pollInterval: const Duration(seconds: 2),
      clock: () => now,
    );
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  Future<void> settle(WidgetTester tester, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      now = now.add(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<GlobalKey<NavigatorState>> host(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
    return nav;
  }

  Future<void> finish(WidgetTester tester) async {
    realtime.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 70));
  }

  RideSnapshot stored(RideStatus status, {MatchedDriver? driver}) =>
      RideSnapshot(
        status: status,
        savedAt: DateTime.now(),
        searchStartedAt: DateTime.now(),
        pickupAddress: 'Pickup',
        destinationAddress: 'Drop-off',
        pickupLat: 59.1955,
        pickupLng: 17.6165,
        destinationLat: 59.2,
        destinationLng: 17.63,
        rideType: 'Movera',
        price: 149,
        paymentMethod: 'Cash',
        rideId: _ride,
        version: server.version,
        driver: driver,
      );

  /// The search screen, as after a booking.
  Future<FindingDriverController> openFinding(WidgetTester tester) async {
    AppScope.instance.ride
      ..rideId = _ride
      ..status = RideStatus.findingDriver;
    await RideSnapshotStore.save(stored(RideStatus.findingDriver));
    final nav = await host(tester);
    final controller = FindingDriverController(realtime: realtime, api: api);
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.findingDriver),
          builder: (_) => FindingDrivers(
            pickupAddress: 'Pickup',
            destinationAddress: 'Drop-off',
            pickupPosition: const LatLng(59.1955, 17.6165),
            destinationPosition: const LatLng(59.2, 17.63),
            rideType: 'Movera',
            price: 149,
            paymentMethod: 'Cash',
            realtime: realtime,
            controller: controller,
            riderLocation: _Location(),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(find.byType(FindingDrivers), findsOneWidget);
    expect(find.byType(WaitingForDriver), findsNothing);
    return controller;
  }

  /// The search's own check reads the match; "Driver found" is not open yet.
  Future<void> searchReadsMatch(
    WidgetTester tester,
    FindingDriverController controller,
  ) async {
    unawaited(controller.checkServerSearchState());
    for (var i = 0; i < 50 && !AppScope.instance.ride.status.isMatched; i++) {
      await tester.pump();
    }
    expect(AppScope.instance.ride.status.isMatched, isTrue);
    expect(find.byType(WaitingForDriver), findsNothing);
  }

  /// "Driver found" alone, as a restart opens it from the phone's copy.
  Future<void> openWaitingAfterRestart(WidgetTester tester) async {
    const ali = MatchedDriver(id: 'drv-ali', firstName: 'Ali');
    await RideSnapshotStore.save(
      stored(RideStatus.driverArriving, driver: ali),
    );
    AppScope.instance.ride.backendReconcile(
      RideStatus.driverArriving,
      id: _ride,
      version: server.version,
    );
    final nav = await host(tester);
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.waitingForDriver),
          builder: (_) => WaitingForDriver(
            pickupAddress: 'Pickup',
            destinationAddress: 'Drop-off',
            pickupPosition: const LatLng(59.1955, 17.6165),
            destinationPosition: const LatLng(59.2, 17.63),
            rideType: 'Movera',
            price: 149,
            paymentMethod: 'Cash',
            driver: ali,
            rideId: _ride,
            realtime: realtime,
          ),
        ),
      ),
    );
  }

  void expectSearching() {
    expect(
      find.byType(WaitingForDriver),
      findsNothing,
      reason:
          'the server says ${server.status} (version ${server.version}, '
          '"Driver found" on screen: '
          '${find.text('Driver found').evaluate().isNotEmpty}, '
          'read ${server.reads} times, ${server.opened} streams opened), so "Driver found" must be gone',
    );
    expect(AppScope.instance.ride.status, RideStatus.findingDriver);
  }

  testWidgets('control: driver cancels on an open app, then a second '
      'driver takes the ride', (tester) async {
    await openFinding(tester);
    server.accepted(_ali);
    await settle(tester);
    expect(find.byType(WaitingForDriver), findsOneWidget);

    server.driverCancels();
    await settle(tester, 60);
    expectSearching();
    expect(find.byType(FindingDrivers), findsOneWidget);

    server.accepted(_sara);
    await settle(tester, 60);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(find.textContaining('Sara'), findsWidgets);
    expect(find.textContaining('Ali'), findsNothing);
    expect(
      server.mostOpen,
      lessThanOrEqualTo(1),
      reason: 'one trip stream at a time (${server.opened} opened)',
    );
    await finish(tester);
  });

  testWidgets('restart: the first answer is a plain searching', (tester) async {
    server.accepted(_ali, tell: false);
    final seen = server.version;
    server.driverCancels(tell: false);
    // The phone's copy is from before the cancel.
    server.version = seen;
    await openWaitingAfterRestart(tester);
    server.version = seen + 1;
    await settle(tester, 60);
    expectSearching();
    await finish(tester);
  });

  testWidgets('background on "Driver found": the connection was lost, the '
      'driver cancelled meanwhile', (tester) async {
    await openFinding(tester);
    server.accepted(_ali);
    await settle(tester);
    expect(find.byType(WaitingForDriver), findsOneWidget);

    server.goOffline();
    server.driverCancels(tell: false);
    await settle(tester, 80);
    server.offline = false;
    await settle(tester, 250);
    expectSearching();
    await finish(tester);
  });

  testWidgets('background on the search: accept and cancel arrive together '
      'when the app comes back', (tester) async {
    await openFinding(tester);
    server.goOffline();
    await settle(tester, 20);
    server.accepted(_ali, tell: false);
    server.driverCancels(tell: false);
    // The stream replays both missed events after each other.
    server.offline = false;
    await settle(tester, 250);
    expectSearching();
    expect(find.byType(FindingDrivers), findsOneWidget);
    await finish(tester);
  });

  testWidgets('streams refused (over the limit): the reads still carry the '
      'cancel', (tester) async {
    server.refuseStreams = true;
    await openFinding(tester);
    server.accepted(_ali, tell: false);
    await settle(tester, 60);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    server.driverCancels(tell: false);
    await settle(tester, 100);
    expectSearching();
    expect(server.opened, 0);
    await finish(tester);
  });

  testWidgets('FAULT the driver accepts and cancels within the same second', (
    tester,
  ) async {
    await openFinding(tester);
    server.accepted(_ali);
    server.driverCancels();
    await settle(tester, 250);
    expectSearching();
    expect(find.byType(FindingDrivers), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
    'FAULT the search itself read the match, and the driver cancelled '
    'before "Driver found" had its first answer',
    (tester) async {
      final controller = await openFinding(tester);
      server.refuseStreams = true; // only the normal read answers
      // The stream is silent; the search's own check reads the match.
      server.accepted(_ali, tell: false);
      await searchReadsMatch(tester, controller);
      server.driverCancels(tell: false);
      await settle(tester, 250);
      expectSearching();
      await finish(tester);
    },
  );

  testWidgets('the same, and a second driver then takes the ride: the rider '
      'sees the second driver', (tester) async {
    final controller = await openFinding(tester);
    server.refuseStreams = true; // only the normal read answers
    server.accepted(_ali, tell: false);
    await searchReadsMatch(tester, controller);
    server.driverCancels(tell: false);
    await settle(tester, 60);
    server.accepted(_sara);
    await settle(tester, 60);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(find.textContaining('Sara'), findsWidgets);
    expect(find.textContaining('Ali'), findsNothing);
    await finish(tester);
  });

  testWidgets('FAULT the missed accept and cancel are replayed before the '
      'first normal read', (tester) async {
    await openFinding(tester);
    server.goOffline();
    await settle(tester, 20);
    server.accepted(_ali, tell: false);
    server.driverCancels(tell: false);
    server.failReads = true;
    server.offline = false;
    await settle(tester, 150);
    server.failReads = false;
    await settle(tester, 250);
    expectSearching();
    await finish(tester);
  });

  testWidgets('an old searching replayed after a second driver took the '
      'ride: the rider keeps the second driver', (tester) async {
    await openFinding(tester);
    server.accepted(_ali);
    await settle(tester);
    server.driverCancels();
    await settle(tester, 100);
    expect(find.byType(WaitingForDriver), findsNothing);
    // "Driver found" opens for Sara; its new stream replays the whole ride
    // (Ali, his cancel, Sara) and no read answers first.
    server.failReads = true;
    server.accepted(_sara);
    for (var i = 0; i < 80; i++) {
      await settle(tester, 1);
      expect(find.byType(DriverCancelledNotice), findsNothing);
    }
    server.failReads = false;
    await settle(tester, 80);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(find.textContaining('Sara'), findsWidgets);
    expect(AppScope.instance.ride.status, RideStatus.driverArriving);
    await finish(tester);
  });

  testWidgets('an open app: the driver cancel is told, an admin move is not', (
    tester,
  ) async {
    await openFinding(tester);
    server.accepted(_ali);
    await settle(tester);
    server.driverCancels();
    await settle(tester, 15);
    expect(find.byType(DriverCancelledNotice), findsWidgets);
    await settle(tester, 80);
    server.accepted(_sara);
    await settle(tester);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    server.adminMoves();
    for (var i = 0; i < 60; i++) {
      await settle(tester, 1);
      expect(find.byType(DriverCancelledNotice), findsNothing);
    }
    expectSearching();
    await finish(tester);
  });

  testWidgets('FAULT an admin moves the ride before the first answer: back '
      'to the search, no "cancelled" text', (tester) async {
    final controller = await openFinding(tester);
    server.refuseStreams = true; // only the normal read answers
    server.accepted(_ali, tell: false);
    await searchReadsMatch(tester, controller);
    server.adminMoves(tell: false);
    for (var i = 0; i < 100; i++) {
      await settle(tester, 1);
      expect(find.byType(DriverCancelledNotice), findsNothing);
    }
    expectSearching();
    await finish(tester);
  });

  // Today's behaviour, kept on purpose.
  testWidgets('a booked ride given back before its driver drove: unchanged', (
    tester,
  ) async {
    server.booked = true;
    final controller = await openFinding(tester);
    server.refuseStreams = true; // only the normal read answers
    server.change('accepted', by: _ali, kind: 'driver_accepted', tell: false);
    await searchReadsMatch(tester, controller);
    server.driverCancels(tell: false);
    await settle(tester, 100);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(find.byType(DriverCancelledNotice), findsNothing);
    await finish(tester);
  });

  testWidgets('FAULT a booked ride whose driver was on the way goes back to '
      'the search', (tester) async {
    server.booked = true;
    final controller = await openFinding(tester);
    server.refuseStreams = true; // only the normal read answers
    server.accepted(_ali, tell: false);
    await searchReadsMatch(tester, controller);
    server.driverCancels(tell: false);
    await settle(tester, 250);
    expectSearching();
    await finish(tester);
  });

  /// Every way the app hears the server while "Driver found" is open. The
  /// feed never saw the match, so each brings a plain `searching`, and only
  /// the named way brings it.
  final livePaths = <String, Future<void> Function()>{
    'the stream': () async {
      server.change('searching', kind: 'trip_projection');
    },
    'a normal read': () => realtime.reconnectAndResync(_ride),
    'a push that is tapped': () => openRideFromNotification(_ride),
    'the app opened again': () =>
        RideRestoreCoordinator.instance.resumeIfNeeded(),
  };
  for (final MapEntry(key: way, value: hear) in livePaths.entries) {
    testWidgets(
      'FAULT live path, $way: a real searching goes back to the search',
      (tester) async {
        final before = AppScope.instance.rideRealtime;
        addTearDown(() => AppScope.instance.rideRealtime = before);
        realtime.dispose();
        realtime = ApiRideRealtime(
          api: api,
          pollInterval: const Duration(hours: 1), // no read by itself
          clock: () => now,
        );
        AppScope.instance.rideRealtime = realtime;
        final stream = way == 'the stream';
        final controller = await openFinding(tester);
        server.accepted(_ali, tell: false);
        await searchReadsMatch(tester, controller);
        server._log.clear(); // the accept is not replayed to the feed
        server.failReads = true;
        server.refuseStreams = !stream;
        await settle(tester, 40);
        expect(find.byType(WaitingForDriver), findsOneWidget);
        server.reads = 0;
        server.opened = 0;

        if (!stream) {
          server.change('searching', kind: 'trip_projection', tell: false);
          server.failReads = false;
          await settle(tester, 20);
          expect(
            find.byType(WaitingForDriver),
            findsOneWidget,
            reason: 'nothing told the app yet',
          );
          expect(server.reads, 0);
        }
        unawaited(hear());
        await settle(tester, 60);
        expect(stream ? server.reads : server.opened, 0);
        expectSearching();
        expect(find.byType(DriverCancelledNotice), findsNothing);
        await finish(tester);
      },
    );
  }

  // Fable 3's rule: "cancelled" only when the server's own event said so. The
  // feed has seen the driver; only a normal read brings the change.
  for (final who in ['admin', null]) {
    testWidgets('RULE a drop learned from a normal read only (server names '
        '${who ?? 'nobody'}): '
        'back to the search, no "cancelled" text', (tester) async {
      await openFinding(tester);
      server.accepted(_ali);
      await settle(tester);
      expect(find.byType(WaitingForDriver), findsOneWidget);
      server.goOffline();
      server.givenBackBy = who;
      server.change('searching', kind: 'trip_projection', tell: false);
      server.refuseStreams = true;
      server.offline = false;
      for (var i = 0; i < 120; i++) {
        await settle(tester, 1);
        expect(find.byType(DriverCancelledNotice), findsNothing);
      }
      expectSearching();
      await finish(tester);
    });
  }

  testWidgets('RULE a second driver seen on a normal read only: the second '
      'driver, no "cancelled" text', (tester) async {
    await openFinding(tester);
    server.accepted(_ali);
    await settle(tester);
    server.goOffline();
    server.adminMoves(tell: false);
    server.givenBackBy = null;
    server.accepted(_sara, tell: false);
    server.refuseStreams = true;
    server.offline = false;
    for (var i = 0; i < 120; i++) {
      await settle(tester, 1);
      expect(find.byType(DriverCancelledNotice), findsNothing);
    }
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(find.textContaining('Sara'), findsWidgets);
    await finish(tester);
  });
}
