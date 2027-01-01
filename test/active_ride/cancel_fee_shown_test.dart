// A cancel the phone kept for later is sent only for a fee the rider was
// shown. Every step goes through the real ride page, the real outbox and the
// real API client; the server takes the fee of the moment the cancel arrives
// and says it on the trip (cancelPreview), as movera-server does.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/open_cancel_via_menu.dart';

const _id = 'trp_fee_0001';
const _other = 'trp_fee_0002';

class _Trip {
  String status = 'accepted';
  int version = 4;
  int fee = 0;
  bool says = true;
  int? charged;
}

class _Server {
  bool online = true;
  void Function()? onPost;
  final trips = {_id: _Trip()};
  final posts = <String>[];
  _Trip get trip => trips[_id]!;

  Map<String, Object?> json(String id) {
    final t = trips[id]!;
    Map<String, Object?> money(int minor) => {
      'amountMinor': minor,
      'currency': 'SEK',
    };
    return {
      'tripId': id,
      'kind': 'live',
      'status': t.status,
      'version': t.version,
      'fare': money(25900),
      if (t.says && !t.status.startsWith('cancelled'))
        'cancelPreview': {
          'feeNow': money(t.fee),
          'kind': t.status == 'arrived' ? 'no_show' : 'cancel',
        },
      if (t.status.startsWith('cancelled_by_'))
        'cancellation': {
          'actor': t.status.split('_').last,
          'feeKind': 'cancel',
          'fee': t.charged == null || t.charged == 0 ? null : money(t.charged!),
        },
    };
  }

  Future<http.Response> call(http.Request r) async {
    final cancel = r.method == 'POST' && r.url.path.endsWith('/cancel');
    if (cancel) onPost?.call();
    if (!online) throw http.ClientException('no line');
    final id = r.url.pathSegments.firstWhere(
      trips.containsKey,
      orElse: () => '',
    );
    if (id.isEmpty) return http.Response('{}', 200);
    final t = trips[id]!;
    if (cancel) {
      posts.add(id);
      if (t.status.startsWith('cancelled') ||
          jsonDecode(r.body)['expectedVersion'] != t.version) {
        return http.Response(
          jsonEncode({'code': 'version_mismatch', 'projection': json(id)}),
          409,
        );
      }
      t
        ..charged = t.fee
        ..status = 'cancelled_by_rider'
        ..version += 1;
    }
    return http.Response(jsonEncode(json(id)), 200);
  }
}

class _Feed implements RideRealtime {
  final _events = StreamController<RideRealtimeEvent>.broadcast();
  int _n = 0;

  void add(RideStatus status, Map<String, Object?> payload) => _events.add(
    RideRealtimeEvent(
      tripId: _id,
      status: status,
      sequence: ++_n,
      version: 4,
      driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
      payload: payload,
    ),
  );

  @override
  bool get supportsRiderSignals => false;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => _events.stream;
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
  void dispose() => unawaited(_events.close());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _Server server;
  late ApiClient api;
  late _Feed feed;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
    server = _Server();
    feed = _Feed();
    api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
      client: MockClient(server.call),
    );
  });
  tearDown(() {
    WaitingForDriver.cancelFeeClock = DateTime.now;
    feed.dispose();
  });

  Future<void> settle(WidgetTester t, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester t, {Map<String, Object?>? preview}) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final arrived = server.trip.status == 'arrived';
    final status = arrived
        ? RideStatus.driverWaiting
        : RideStatus.driverAssigned;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(status, id: _id)
      ..observeProjection(server.json(_id).cast());
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: WaitingForDriver(
          pickupAddress: 'Sveavägen 1',
          destinationAddress: 'Hornsgatan 2',
          pickupPosition: const LatLng(59.34, 18.05),
          destinationPosition: const LatLng(59.31, 18.04),
          rideType: 'Movera',
          categoryId: 'economy',
          price: 259,
          currency: 'SEK',
          paymentMethod: 'Cash',
          rideId: _id,
          driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
          realtime: feed,
          persistRideSnapshot: false,
          controller: ActiveRideController(api: api),
        ),
      ),
    );
    await settle(t, 2);
    feed.add(status, {
      wholeProjectionKey: true,
      cancelPreviewKey: preview ?? server.json(_id)['cancelPreview'],
    });
    await settle(t, 8);
  }

  final submit = find.byKey(const ValueKey('cancel-reason-submit'));

  Future<void> confirm(WidgetTester t) async {
    await t.ensureVisible(find.text('Driver or car'));
    await t.pump();
    await t.tap(find.text('Driver or car'));
    await t.pump();
    await t.ensureVisible(submit);
    await t.pump();
    await t.tap(submit);
    await settle(t);
  }

  /// The rider confirms on the page with no line: the cancel is kept.
  Future<void> cancelOffline(WidgetTester t) async {
    await openCancelViaMenu(t);
    await settle(t, 10);
    server.online = false;
    await confirm(t);
    expect(await PendingCancelStore.all(), hasLength(1));
    expect(server.posts, isEmpty);
    expect(submit, findsNothing);
  }

  /// The line is back and the phone sends what it kept.
  Future<void> back(WidgetTester t) async {
    server.online = true;
    await t.runAsync(
      () => FindingDriverController.flushPendingCancels(api: api),
    );
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  const unseen = 'sent for a fee the rider was not shown';

  testWidgets('shown free, 50 kr now: not sent, asked again with 50 kr; '
      'confirmed: one cancel, 50 kr', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(server.trip.status, 'accepted');
    expect(await PendingCancelStore.all(), isEmpty);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    expect(find.textContaining('50'), findsWidgets);
    await confirm(t);
    expect(server.posts, [_id]);
    expect(server.trip.charged, 5000);
    await close(t);
  });

  testWidgets('asked again and closed: the ride goes on, nothing is sent '
      'later', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(submit, findsOneWidget);
    Navigator.of(t.element(submit)).pop();
    await settle(t);
    await back(t);
    expect(server.posts, isEmpty);
    expect(server.trip.status, 'accepted');
    expect(submit, findsNothing, reason: 'asked once');
    await close(t);
  });

  testWidgets('the driver had arrived: the no-show fee is shown, not taken', (
    t,
  ) async {
    server.trip.status = 'arrived';
    await open(t);
    await cancelOffline(t);
    server.trip.fee = 12900;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(
      find.textContaining('Cancelling now counts as a no-show'),
      findsOneWidget,
    );
    await close(t);
  });

  testWidgets('50 kr shown, 80 kr now: asked again', (t) async {
    server.trip.fee = 5000;
    await open(t);
    await cancelOffline(t);
    server.trip.fee = 8000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('80'), findsWidgets);
    expect(submit, findsOneWidget);
    await close(t);
  });

  for (final now in [5000, 3000, 0]) {
    testWidgets('control: 50 kr shown, ${now ~/ 100} kr now: sent as it is', (
      t,
    ) async {
      server.trip.fee = 5000;
      await open(t);
      await cancelOffline(t);
      server.trip.fee = now;
      await back(t);
      expect(server.posts, [_id]);
      expect(server.trip.charged, now);
      expect(submit, findsNothing);
      await close(t);
    });
  }

  testWidgets('the trip does not say the fee: not sent, asked again', (
    t,
  ) async {
    await open(t);
    await cancelOffline(t);
    server.trip
      ..fee = 5000
      ..says = false;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(submit, findsOneWidget);
    await close(t);
  });

  testWidgets('the app is in the background: nothing is sent, he is asked '
      'when he opens it', (t) async {
    await open(t);
    await cancelOffline(t);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(submit, findsNothing);
    server.trip.fee = 6000;
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    expect(find.textContaining('60'), findsWidgets);
    expect(submit, findsOneWidget);
    expect(server.posts, isEmpty);
    await close(t);
  });

  testWidgets('the app was closed meanwhile: he is asked when the ride '
      'opens again', (t) async {
    await open(t);
    await cancelOffline(t);
    await close(t);
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    await open(t);
    await settle(t);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    expect(submit, findsOneWidget);
    await close(t);
  });

  testWidgets('the fee starts while the first try is out: the second try '
      'does not go', (t) async {
    var now = DateTime.now();
    WaitingForDriver.cancelFeeClock = () => now;
    await open(
      t,
      preview: {
        'feeNow': {'amountMinor': 0, 'currency': 'SEK'},
        'kind': 'cancel',
        'freeUntil': now
            .add(const Duration(minutes: 1))
            .toUtc()
            .toIso8601String(),
        'feeAfterFree': {'amountMinor': 5000, 'currency': 'SEK'},
      },
    );
    await openCancelViaMenu(t);
    await settle(t, 10);
    var tries = 0;
    server
      ..online = false
      ..onPost = () {
        tries++;
        now = now.add(const Duration(minutes: 2));
        server.trip.fee = 5000;
      };
    await confirm(t);
    expect(tries, 1, reason: unseen);
    expect(await PendingCancelStore.all(), hasLength(1));
    await close(t);
  });

  testWidgets('control: the driver cancelled meanwhile: nothing is sent or '
      'asked', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip
      ..fee = 5000
      ..status = 'cancelled_by_driver'
      ..version = 5;
    await back(t);
    expect(server.posts, isEmpty);
    expect(submit, findsNothing);
    expect(await PendingCancelStore.all(), isEmpty);
    await close(t);
  });

  testWidgets('two kept cancels: the free one goes, the other is asked', (
    t,
  ) async {
    await open(t);
    await cancelOffline(t);
    server.trips[_other] = _Trip();
    await PendingCancelStore.add(
      const PendingCancel(
        rideId: _other,
        reasonId: 'plans_changed',
        idempotencyKey: 'k2',
        expectedVersion: 4,
      ),
    );
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, [_other], reason: unseen);
    expect(server.trips[_other]!.charged, 0);
    expect(submit, findsOneWidget);
    await close(t);
  });

  for (final status in ['requested', 'searching']) {
    test('control: a ride still $status has no driver and names no fee: the '
        'kept cancel goes out', () async {
      server.trip
        ..status = status
        ..says = false;
      await PendingCancelStore.enqueue(rideId: _id, expectedVersion: 4);
      final results = await FindingDriverController.flushPendingCancels(
        api: api,
      );
      expect(results[_id], PendingCancelResult.sent);
      expect(server.posts, hasLength(1));
      expect(server.trip.charged ?? 0, 0);
      expect(await PendingCancelStore.takeAskAgain(_id), isFalse);
    });
  }

  test('a cancel kept by an older version counts as shown free', () async {
    SharedPreferences.setMockInitialValues({
      'movera_pending_cancels': [
        jsonEncode({
          'rideId': _id,
          'reasonId': 'plans_changed',
          'idempotencyKey': 'k',
          'command': 'cancel',
          'expectedVersion': 4,
        }),
      ],
    });
    server.trip.fee = 5000;
    await FindingDriverController.flushPendingCancels(api: api);
    expect(server.posts, isEmpty, reason: unseen);
    expect(server.trip.status, 'accepted');
  });
}
