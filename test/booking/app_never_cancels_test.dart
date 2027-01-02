// Owner 2 Jan 2027, two rides: the app never cancels a ride by itself. Book is
// on its way while the page of the rider's booked ride opens by itself: nothing
// is cancelled, nothing is forgotten, and the server says which ride shows.
// The stand-in server answers as the real one does: one live ride, a stored
// answer per key, `expectedVersion` needed, the active trip is the live one.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _n = 0;
// The live ride he presses Book for. Its own id per test: the session keeps
// the versions it saw.
String a = '';
const b = 'trp_booked_before'; // his booked ride, whose search starts

class Server {
  final trips = <String, Map<String, dynamic>>{};
  final sent = <String>[];
  Completer<void>? holdBook;
  bool bookAnswerLost = false;
  bool cancelLost = false;
  void Function()? afterCreate;

  /// The ride the active-trip read names, when it is not the live one.
  String? names;
  bool activeDown = false;
  int activeReads = 0;
  final _keys = <String, String>{};

  Map<String, dynamic> trip(String id, String kind) => {
    'tripId': id,
    'kind': kind,
    'status': 'searching',
    'version': 3,
    'createdAt': '2027-01-02T09:00:00Z',
    'updatedAt': '2027-01-02T09:00:00Z',
    if (kind == 'scheduled') 'scheduledAt': '2027-01-02T09:20:00Z',
    'categoryId': 'economy',
    'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
    'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': '$id street'},
    'stops': <Object>[],
    'fare': {'amountMinor': 9500, 'currency': 'SEK'},
    'fareLines': <Object>[],
    'paymentMethod': 'cash',
  };

  void offered() => trips[a]!
    ..['status'] = 'offered'
    ..['version'] = (trips[a]!['version'] as int) + 1;
  void accepted({int fee = 0}) => trips[a]!
    ..['status'] = 'accepted'
    ..['driver'] = {'driverId': 'd1', 'firstName': 'Anna'}
    ..['cancelPreview'] = {
      'feeNow': {'amountMinor': fee, 'currency': 'SEK'},
      'kind': 'cancel',
    }
    ..['version'] = (trips[a]!['version'] as int) + 1;

  static bool over(Map<String, dynamic> t) =>
      (t['status'] as String).startsWith('cancelled');

  http.Response j(Object o, [int s = 200]) => http.Response(
    jsonEncode(o),
    s,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> call(http.Request r) async {
    final p = r.url.path;
    if (r.method == 'POST' && p == '/api/v1/trips') {
      final key = r.headers['Idempotency-Key']!;
      // The unique index: one live ride of one rider.
      if (!_keys.containsKey(key)) {
        if (trips.values.any((t) => t['kind'] == 'live' && !over(t))) {
          return j({
            'code': 'conflict',
            'message': '',
            'reason': 'active_trip_exists',
          }, 409);
        }
        trips[a] = trip(a, 'live');
        _keys[key] = jsonEncode(trips[a]);
      }
      if (holdBook case final h?) await h.future;
      if (bookAnswerLost) throw http.ClientException('no answer');
      final answer = _keys[key]!;
      afterCreate?.call();
      return http.Response(answer, 201);
    }
    if (p == '/api/v1/rider/trips/active') {
      activeReads++;
      if (activeDown) throw http.ClientException('no answer');
      if (trips[names] case final t?) return j(t);
      final open = trips.values.where((t) => !over(t));
      final t =
          open.where((t) => t['kind'] == 'live').firstOrNull ??
          open.firstOrNull;
      return t == null ? http.Response('', 204) : j(t);
    }
    final id = r.url.pathSegments.firstWhere(
      trips.containsKey,
      orElse: () => '',
    );
    if (r.method == 'POST' && p.endsWith('/cancel')) {
      if (cancelLost) {
        sent.add('cancel $id ${r.body} -> no line');
        throw http.ClientException('no line');
      }
      final http.Response out;
      final t = trips[id]!;
      final body = jsonDecode(r.body) as Map;
      if (body['expectedVersion'] is! int) {
        out = j({
          'code': 'bad_request',
          'message': '',
          'reason': 'invalid_body',
        }, 400);
      } else if (body['expectedVersion'] != t['version']) {
        out = j({
          'code': 'version_mismatch',
          'message': '',
          'projection': t,
        }, 409);
      } else if (over(t)) {
        out = j({
          'code': 'invalid_transition',
          'message': '',
          'projection': t,
        }, 409);
      } else {
        final fee = (t['cancelPreview'] as Map?)?['feeNow'] as Map?;
        t
          ..['status'] = 'cancelled_by_rider'
          ..['version'] = (t['version'] as int) + 1
          ..['cancellation'] = {
            'actor': 'rider',
            'fee': fee == null || fee['amountMinor'] == 0 ? null : fee,
          };
        out = j(t);
      }
      sent.add('cancel $id ${r.body} -> ${out.statusCode}');
      return out;
    }
    if (r.method == 'GET' && id.isNotEmpty) return j(trips[id]!);
    return j({});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Server server;
  late ApiClient api;
  late ApiActiveTripRepository active;
  late RideRestoreCoordinator restore;
  final replaced = <Widget>[];

  setUp(() {
    a = 'trp_just_booked_${++_n}';
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
    replaced.clear();
    server = Server();
    api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(server.call),
    );
    // As di.dart makes it.
    active = ApiActiveTripRepository(
      api: api,
      onTrip: (trip) => AppScope.instance.ride.observeKind(trip),
    );
    restore =
        RideRestoreCoordinator(
            resync: (_) async {},
            authRequired: () => false,
            serverActiveTrip: active.fetchActive,
          )
          ..debugAtRoot = (() => false)
          ..onReplaceRoot = replaced.add;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });

  Future<String> book(BookingCoordinator c) => c.submitFinding(
    pickupAddress: 'Sergels torg',
    destinationAddress: 'Hamngatan 1',
    pickupLat: 59.3326,
    pickupLng: 18.0649,
    destinationLat: 59.3143,
    destinationLng: 18.0735,
    rideType: 'economy',
    price: 95,
    paymentMethod: 'cash',
    quoteId: 'q1',
    quoteSignedPayload: 's',
    quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
    quoteTotalMinor: 9500,
  );

  /// The booked ride's search starts while Book is on its way: the trip watch
  /// asks the server, and the app itself puts that ride's page on screen.
  Future<FindingDriverController> bookedRideTakesTheScreen() async {
    final page = await restore.resumeIfNeeded();
    expect(page, isA<FindingDrivers>());
    expect(replaced.single, isA<FindingDrivers>());
    final snapshot = await RideSnapshotStore.read();
    expect(snapshot!.rideId, b);
    // What that page does as it opens.
    final owner = FindingDriverController(
      realtime: MockRideRealtime(assignAfter: const Duration(days: 1)),
      store: FindingDriverRepository(),
      api: api,
      delayedAfter: Duration.zero,
    );
    owner.start(snapshot: snapshot, onTick: (_) {}, onMatched: () {});
    addTearDown(() {
      FindingDriverController.active = null;
      owner.dispose();
    });
    expect(FindingDriverController.active?.ownedRideId, b);
    return owner;
  }

  Future<String> run({
    void Function()? afterCreate,
    bool bookAnswerLost = false,
    String? names,
    bool activeDown = false,
  }) async {
    server.holdBook = Completer<void>();
    final going = book(BookingCoordinator(api: api, activeTrips: active));
    unawaited(going.then<void>((_) {}, onError: (Object _) {}));
    // The server has made A already, or makes it just after: the screen read
    // below happened before that, when B was the only one.
    await pumpEventQueue();
    final made = server.trips.remove(a);
    server.trips[b] = server.trip(b, 'scheduled');
    await bookedRideTakesTheScreen();
    if (made != null) server.trips[a] = made;
    server
      ..afterCreate = afterCreate
      ..bookAnswerLost = bookAnswerLost
      ..names = names
      ..activeDown = activeDown;
    server.holdBook!.complete();
    final id = await going;
    return id;
  }

  /// The ride he just booked lives on and is the ride the app holds.
  Future<void> madeRideStands(String id, String status) async {
    expect(server.sent, isEmpty, reason: 'nobody pressed Cancel');
    expect(await PendingCancelStore.all(), isEmpty);
    expect(server.trips[a]!['status'], status);
    expect(server.trips[b]!['status'], 'searching');
    expect(id, a);
    expect(AppScope.instance.ride.rideId, a);
    expect((await RideSnapshotStore.read())?.rideId, a);
  }

  test('the answer to Book comes: the server names the ride made', () async {
    await madeRideStands(await run(), 'searching');
  });

  test('the answer to Book is lost and the ride found again', () async {
    await madeRideStands(await run(bookAnswerLost: true), 'searching');
  });

  test('offered to a driver meanwhile', () async {
    await madeRideStands(await run(afterCreate: server.offered), 'offered');
  });

  test('a driver took it meanwhile; a new start opens its page', () async {
    await madeRideStands(await run(afterCreate: server.accepted), 'accepted');
    restore.debugNewStart();
    final page = await restore.root();
    expect((page as FindingDrivers).destinationAddress, 'Hamngatan 1');
  });

  test('the server cannot be asked: the ride made is not lost', () async {
    await madeRideStands(await run(activeDown: true), 'searching');
  });

  test('the server names the booked ride: its page stays, the ride made '
      'lives on and is found once the server names it', () async {
    final reads = server.activeReads;
    expect(await run(names: b), b);
    expect(server.activeReads, greaterThan(reads));
    expect(server.sent, isEmpty);
    expect(await PendingCancelStore.all(), isEmpty);
    expect(server.trips[a]!['status'], 'searching');
    expect(AppScope.instance.ride.rideId, b);
    expect((await RideSnapshotStore.read())?.rideId, b);
    // The booked ride is over.
    server.names = null;
    await RideSnapshotStore.clear();
    restore.showing = RestoredSurface.home;
    expect((await restore.adoptServerActiveTrip())?.rideId, a);
  });

  testWidgets('a driver is on his way: the push of that ride opens it in place '
      'of the booked ride', (t) async {
    // The phone still holds the booked ride.
    await t.runAsync(() => run(names: b));
    server
      ..names = null
      ..accepted();
    final app = RideRestoreCoordinator.instance
      ..onReplaceRoot = replaced.add
      ..debugServerActiveTrip = active.fetchActive;
    addTearDown(
      () => app
        ..onReplaceRoot = null
        ..debugServerActiveTrip = null,
    );
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: moveraNavigatorKey,
        home: const Scaffold(body: Text('booked')),
      ),
    );
    final tap = openRideFromPush(
      a,
      rides: () => const Scaffold(body: Text('RIDES')),
    );
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(await tap, isTrue);
    expect(find.text('This ride has ended.'), findsNothing);
    expect(find.text('RIDES'), findsNothing);
    expect(replaced.last, isA<WaitingForDriver>());
    expect((await RideSnapshotStore.read())?.rideId, a);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 15));
  });

  group('a cancel an older build of the app made by itself is kept here', () {
    for (final (name, mark) in [
      (
        'by its key',
        {'idempotencyKey': 'duplicate-ride-cancel-1b0c', 'expectedVersion': 3},
      ),
      (
        'by its mark',
        {'idempotencyKey': 'ride-cancel-1b0c', 'sendsShownFee': false},
      ),
    ]) {
      test('$name: dropped, never sent; the rider\'s own one goes', () async {
        SharedPreferences.setMockInitialValues({
          'movera_pending_cancels': [
            jsonEncode({
              'rideId': a,
              'reasonId': null,
              'command': 'cancel',
              ...mark,
            }),
            jsonEncode({
              'rideId': b,
              'reasonId': null,
              'command': 'cancel',
              'idempotencyKey': 'ride-cancel-77aa',
              'expectedVersion': 3,
            }),
          ],
        });
        server.trips[a] = server.trip(a, 'live');
        server.accepted(fee: 5000);
        server.trips[b] = server.trip(b, 'live');
        final results = await FindingDriverController.flushPendingCancels(
          api: api,
        );
        expect(results.keys, [b]);
        expect(server.sent.single, startsWith('cancel $b '));
        expect(server.trips[a]!['status'], 'accepted');
        final kept = (await SharedPreferences.getInstance()).getStringList(
          'movera_pending_cancels',
        );
        expect(kept, isEmpty);
      });
    }
  });
}
