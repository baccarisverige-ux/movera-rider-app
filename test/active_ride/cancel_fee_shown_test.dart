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
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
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

  /// The app's ride session lives on between the tests: each trip is newer.
  static int last = 0;
  int version = last += 10;
  int fee = 0;
  bool says = true;
  bool? headingFree;
  int? charged;
}

class _Server {
  bool online = true;
  void Function()? onPost;

  /// Called on every read of the trip; true: that read has no line.
  bool Function()? readFails;

  /// Reads still answered; every later one hangs until [freed] completes, and
  /// then brings the trip as it was when it was asked. Null: all answered.
  int? readsLeft;
  final freed = Completer<void>();

  /// The next cancel waits here on its way to the server.
  Future<void> Function()? hold;
  final trips = {_id: _Trip()};
  final posts = <String>[];

  /// The `shownFee` of every cancel that arrived (contract
  /// `priceDisplay.cancelPreview.shownFee`).
  final shown = <Object?>[];

  /// Every cancel's key and body, and what the server keeps of them: a key
  /// again with the same body gets its stored answer, with another body it is
  /// refused (`idempotency_key_reused`, without the trip).
  final sent = <({String key, String body})>[];
  final _stored = <String, ({String body, String answer})>{};

  /// A cancel arrives and counts, but its answer never reaches the phone.
  bool answersLost = false;

  /// How a cancel of a ride that is over is refused.
  String overCode = 'version_mismatch';

  /// What a cancel costs when the trip itself says less, or nothing.
  int? chargedNow;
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
      if (t.headingFree != null) 'headingCheck': {'freeCancel': t.headingFree},
      if (t.status.startsWith('cancelled_by_'))
        'cancellation': {
          'actor': t.status.split('_').last,
          'feeKind': 'cancel',
          'fee': t.charged == null || t.charged == 0 ? null : money(t.charged!),
        },
    };
  }

  Future<http.Response> call(http.Request r) async {
    if (r.method != 'POST' || !r.url.path.endsWith('/cancel')) return _on(r);
    final key = r.headers['Idempotency-Key']!;
    final before = _stored[key];
    final http.Response answer;
    if (before == null || !online) {
      answer = await _on(r);
      if (answer.statusCode == 200) {
        _stored[key] = (body: r.body, answer: answer.body);
      }
    } else if (before.body == r.body) {
      answer = http.Response(before.answer, 200);
    } else {
      answer = http.Response(
        jsonEncode({
          'code': 'conflict',
          'message': '',
          'reason': 'idempotency_key_reused',
        }),
        409,
      );
    }
    sent.add((key: key, body: r.body));
    if (answersLost) throw http.ClientException('no answer');
    return answer;
  }

  Future<http.Response> _on(http.Request r) async {
    final cancel = r.method == 'POST' && r.url.path.endsWith('/cancel');
    if (hold case final wait? when cancel) {
      hold = null;
      await wait();
    }
    if (cancel) onPost?.call();
    if (r.method == 'GET' && (readFails?.call() ?? false)) {
      throw http.ClientException('no line');
    }
    if (!online) throw http.ClientException('no line');
    final id = r.url.pathSegments.firstWhere(
      trips.containsKey,
      orElse: () => '',
    );
    if (id.isEmpty) return http.Response('{}', 200);
    final t = trips[id]!;
    if (r.method == 'GET') {
      if (readsLeft == 0) {
        final then = jsonEncode(json(id));
        await freed.future;
        return http.Response(then, 200);
      }
      if (readsLeft != null) readsLeft = readsLeft! - 1;
    }
    if (cancel) {
      posts.add(id);
      final sent = (jsonDecode(r.body) as Map)['shownFee'] as Map?;
      shown.add(sent);
      if (t.status.startsWith('cancelled') ||
          jsonDecode(r.body)['expectedVersion'] != t.version) {
        return http.Response(
          jsonEncode({
            'code': t.status.startsWith('cancelled')
                ? overCode
                : 'version_mismatch',
            'projection': json(id),
          }),
          409,
        );
      }
      final fee = chargedNow ?? t.fee;
      if (sent != null &&
          fee > 0 &&
          (sent['currency'] != 'SEK' || fee > (sent['amountMinor'] as int))) {
        // Not the whole ride: only the fee and the version are for the app.
        final now = {
          'tripId': id,
          'status': t.status,
          'version': t.version,
          'cancelPreview': {
            'feeNow': {'amountMinor': fee, 'currency': 'SEK'},
            'kind': 'cancel',
          },
        };
        return http.Response(
          jsonEncode({
            'code': 'conflict',
            'message': '',
            'reason': 'cancel_fee_changed',
            'projection': now,
          }),
          409,
        );
      }
      t
        ..charged = fee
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
      version: _Trip.last,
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
    LiveDataOnly.on = true;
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
    LiveDataOnly.on = false;
    WaitingForDriver.cancelFeeClock = DateTime.now;
    feed.dispose();
  });

  Future<void> settle(WidgetTester t, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester t, {
    Map<String, Object?>? preview,
    bool booked = false,
    bool onHome = false,
  }) async {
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
    final page = WaitingForDriver(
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
    );
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: onHome ? const Scaffold(body: Text('root')) : page,
      ),
    );
    if (onHome) {
      unawaited(
        t
            .state<NavigatorState>(find.byType(Navigator))
            .push(MaterialPageRoute<void>(builder: (_) => page)),
      );
      await settle(t, 10);
    }
    await settle(t, 2);
    feed.add(status, {
      wholeProjectionKey: true,
      cancelPreviewKey: preview ?? server.json(_id)['cancelPreview'],
      if (booked)
        bookedPickupAtKey: DateTime.now()
            .add(const Duration(minutes: 30))
            .toUtc()
            .toIso8601String(),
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

  const notSent = "Couldn't cancel. Your ride is still on — try again.";
  const notShown = "The cancellation fee can't be shown right now.";
  final keptNotice = find.textContaining("we'll retry automatically");
  final free = find.textContaining('No fee');

  testWidgets('the trip does not say the fee: not sent, the page says it is '
      'not cancelled, never "no fee"', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip
      ..fee = 5000
      ..says = false;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(free, findsNothing);
    expect(submit, findsNothing);
    expect(find.text(notSent), findsOneWidget);
    expect(keptNotice, findsNothing);
    expect(await PendingCancelStore.all(), isEmpty);
    await close(t);
  });

  testWidgets('the fee cannot be read for the new question: nothing is sent, '
      'the page says it is not cancelled', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip.fee = 5000;
    var reads = 0;
    server.readFails = () => ++reads > 1;
    await back(t);
    expect(reads, greaterThan(1));
    expect(free, findsNothing);
    expect(submit, findsNothing);
    expect(find.text(notSent), findsOneWidget);
    expect(server.posts, isEmpty);
    await close(t);
  });

  testWidgets('the question opens without a line: it says what the page knows; '
      'his yes is kept with it, and asked again when the fee started', (
    t,
  ) async {
    await open(t);
    server.online = false;
    await openCancelViaMenu(t);
    await settle(t, 10);
    expect(free, findsOneWidget);
    await confirm(t);
    expect((await PendingCancelStore.all()).single.feeShown?.amountMinor, 0);
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    await close(t);
  });

  group('the line hangs', () {
    /// The sheet's own closing (0.3 s), the limit of one fee read (3 s), and
    /// then only the frames that show it: no time passes in them.
    Future<void> limit(WidgetTester t) async {
      await settle(t, 6);
      await t.pump(const Duration(seconds: 3));
      for (var i = 0; i < 5; i++) {
        await t.pump();
      }
    }

    Future<void> yes(WidgetTester t) async {
      await t.ensureVisible(find.text('Driver or car'));
      await t.pump();
      await t.tap(find.text('Driver or car'));
      await t.pump();
      await t.ensureVisible(submit);
      await t.pump();
      await t.tap(submit);
      await limit(t);
    }

    Future<void> end(WidgetTester t) async {
      server.freed.complete();
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await close(t);
    }

    for (final fee in [0, 5000]) {
      testWidgets('${fee ~/ 100} kr known: the question is there within 3 s, '
          'his yes leaves within 3 s', (t) async {
        server.trip.fee = fee;
        await open(t);
        server.readsLeft = 0;
        await openCancelViaMenu(t);
        await limit(t);
        expect(submit, findsOneWidget);
        expect(free, fee == 0 ? findsOneWidget : findsNothing);
        await settle(t, 10);
        await yes(t);
        expect(server.posts, [_id]);
        expect(server.trip.charged, fee);
        await end(t);
      });
    }

    testWidgets('Cancel pressed twice while the fee is read: one question; '
        'kept, it can be asked again', (t) async {
      await open(t);
      server.readsLeft = 0;
      await openCancelViaMenu(t);
      await openCancelViaMenu(t);
      await limit(t);
      await settle(t, 10);
      expect(submit, findsOneWidget);
      Navigator.of(t.element(submit)).pop();
      await settle(t, 10);
      expect(submit, findsNothing);
      expect(server.posts, isEmpty);
      await openCancelViaMenu(t);
      await limit(t);
      expect(submit, findsOneWidget);
      await end(t);
    });

    testWidgets('only after the question opened: his yes leaves within 3 s', (
      t,
    ) async {
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.readsLeft = 0;
      await yes(t);
      expect(server.posts, [_id]);
      await end(t);
    });

    testWidgets('a trip that names no fee: the same', (t) async {
      server.trip.says = false;
      await open(t);
      server.readsLeft = 0;
      await openCancelViaMenu(t);
      await limit(t);
      expect(submit, findsOneWidget);
      expect(find.text(notShown), findsOneWidget);
      await settle(t, 10);
      await yes(t);
      expect(server.posts, [_id]);
      await end(t);
    });

    testWidgets('once the fee was found to be higher: within 3 s the page says '
        'it is not cancelled, never "no fee"', (t) async {
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.trip.fee = 5000;
      server.readsLeft = 1;
      await yes(t);
      expect(server.posts, isEmpty, reason: unseen);
      expect(find.text(notSent), findsOneWidget);
      expect(free, findsNothing);
      await end(t);
    });

    testWidgets('once the server refused his yes and named the fee: asked with '
        'it within 3 s', (t) async {
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.onPost = () => server.trip.fee = 5000;
      server.readsLeft = 1;
      await yes(t);
      expect(server.trip.charged, isNull, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await end(t);
    });
  });

  testWidgets('the trip names no fee, and the driver is not on the way to him: '
      'the question says "no fee"', (t) async {
    server.trip.says = false;
    await open(t);
    server.trip.headingFree = true;
    await openCancelViaMenu(t);
    await settle(t, 10);
    expect(free, findsOneWidget);
    await confirm(t);
    expect(server.posts, [_id]);
    await close(t);
  });

  testWidgets('a trip that never names a fee can still be cancelled', (
    t,
  ) async {
    server.trip.says = false;
    await open(t);
    await openCancelViaMenu(t);
    await settle(t, 10);
    expect(free, findsNothing);
    expect(find.text(notShown), findsOneWidget);
    await confirm(t);
    expect(server.posts, hasLength(1));
    expect(await PendingCancelStore.all(), isEmpty);
    await close(t);
  });

  testWidgets('a trip that never names a fee, cancelled without a line: kept, '
      'and sent when the line is back', (t) async {
    server.trip.says = false;
    await open(t);
    await cancelOffline(t);
    expect((await PendingCancelStore.all()).single.feeShown, isNull);
    await back(t);
    expect(server.posts, hasLength(1));
    expect(await PendingCancelStore.all(), isEmpty);
    await close(t);
  });

  for (final (shown, now) in [(0, 5000), (5000, 12900)]) {
    testWidgets('a good line, ${shown ~/ 100} kr shown, ${now ~/ 100} kr now, '
        'the phone was not told: asked again; confirmed: one cancel', (
      t,
    ) async {
      server.trip.fee = shown;
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.trip.fee = now;
      await confirm(t);
      expect(server.posts, isEmpty, reason: unseen);
      expect(find.textContaining('${now ~/ 100}'), findsWidgets);
      expect(submit, findsOneWidget);
      expect(await PendingCancelStore.all(), isEmpty);
      await confirm(t);
      expect(server.posts, hasLength(1));
      expect(server.trip.charged, now);
      await close(t);
    });

    testWidgets('control: a good line, $now shown and still $now: one cancel', (
      t,
    ) async {
      server.trip.fee = now;
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      await confirm(t);
      expect((server.posts.length, server.trip.charged), (1, now));
      await close(t);
    });
  }

  group('the fee starts after the ride was read (shownFee)', () {
    for (final (before, after) in [(0, 5000), (5000, 12900)]) {
      testWidgets('${before ~/ 100} kr shown, ${after ~/ 100} kr when it '
          'arrives: refused, asked again with it; confirmed: one cancel', (
        t,
      ) async {
        server.trip.fee = before;
        await open(t);
        await openCancelViaMenu(t);
        await settle(t, 10);
        server.onPost = () => server.trip.fee = after;
        await confirm(t);
        expect(server.trip.charged, isNull, reason: unseen);
        expect(server.shown, [
          {'amountMinor': before, 'currency': 'SEK'},
        ]);
        expect(submit, findsOneWidget);
        expect(find.textContaining('${after ~/ 100}'), findsWidgets);
        expect(await PendingCancelStore.all(), isEmpty);
        await confirm(t);
        expect(server.trip.charged, after);
        expect(server.shown.last, {'amountMinor': after, 'currency': 'SEK'});
        expect(server.posts, hasLength(2));
        await close(t);
      });
    }

    testWidgets('the trip itself still says free: the question names the fee '
        'of the refusal, never "no fee"', (t) async {
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.chargedNow = 5000;
      await confirm(t);
      expect(server.trip.charged, isNull, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      expect(find.textContaining('No fee'), findsNothing);
      await confirm(t);
      expect(server.trip.charged, 5000);
      await close(t);
    });

    testWidgets('a trip that never says its fee: the refusal says it, asked '
        'with it', (t) async {
      server.trip
        ..fee = 5000
        ..says = false;
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      expect(find.text(notShown), findsOneWidget);
      await confirm(t);
      expect(server.trip.charged, isNull, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await confirm(t);
      expect(server.trip.charged, 5000);
      await close(t);
    });

    testWidgets('the kept cancel: refused, asked again, not sent again by '
        'itself', (t) async {
      await open(t);
      await cancelOffline(t);
      server.chargedNow = 5000;
      await back(t);
      expect(server.trip.charged, isNull, reason: unseen);
      expect(server.shown, [
        {'amountMinor': 0, 'currency': 'SEK'},
      ]);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      expect(await PendingCancelStore.all(), isEmpty);
      await back(t);
      expect(server.posts, hasLength(1));
      await close(t);
    });

    testWidgets('control: a lower fee when it arrives: cancelled', (t) async {
      server.trip.fee = 5000;
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      server.onPost = () => server.trip.fee = 3000;
      await confirm(t);
      expect((server.posts.length, server.trip.charged), (1, 3000));
      await close(t);
    });
  });

  testWidgets('the phone sends what it kept while his own first try is out: '
      'that try is not forgotten, and he is asked when the line is back', (
    t,
  ) async {
    await open(t);
    await openCancelViaMenu(t);
    await settle(t, 10);
    final gate = Completer<void>();
    server.hold = () async {
      await gate.future;
      server.online = false;
    };
    await confirm(t);
    server.trip.fee = 5000;
    await t.runAsync(
      () => FindingDriverController.flushPendingCancels(api: api),
    );
    gate.complete();
    await settle(t, 40);
    expect(await PendingCancelStore.all(), hasLength(1));
    expect(keptNotice, findsOneWidget);
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    expect(keptNotice, findsNothing);
    await close(t);
  });

  testWidgets('the same, and the second try finds a line: not sent, asked', (
    t,
  ) async {
    await open(t);
    await openCancelViaMenu(t);
    await settle(t, 10);
    final gate = Completer<void>();
    server.hold = () async {
      await gate.future;
      throw http.ClientException('closed');
    };
    await confirm(t);
    server.trip.fee = 5000;
    await t.runAsync(
      () => FindingDriverController.flushPendingCancels(api: api),
    );
    gate.complete();
    await settle(t, 40);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    await close(t);
  });

  testWidgets('the app is open but not in focus (a browser window): asked', (
    t,
  ) async {
    await open(t);
    await cancelOffline(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(
      () => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    server.trip.fee = 5000;
    await back(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    expect(keptNotice, findsNothing);
    await close(t);
  });

  testWidgets('shown again without getting the focus: asked; the kept '
      'notice had gone with the kept cancel', (t) async {
    await open(t);
    await cancelOffline(t);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    addTearDown(
      () => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    server.trip.fee = 5000;
    await back(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t);
    expect(server.posts, isEmpty, reason: unseen);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    expect(keptNotice, findsNothing);
    await close(t);
  });

  test('a ride the app lost track of: not cancelled for a fee nobody was '
      'shown, the question waits for its page', () async {
    server.trip.fee = 5000;
    final c = ActiveRideController(api: api);
    expect(
      await c.cancelUntrackedRide(rideId: _id),
      isNot(RideCancelOutcome.confirmed),
    );
    expect(server.posts, isEmpty, reason: unseen);
    expect(await PendingCancelStore.all(), isEmpty);
    expect(await PendingCancelStore.takeAskAgain(_id), isTrue);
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
    server.onPost = () {
      tries++;
      now = now.add(const Duration(minutes: 2));
      server.trip.fee = 5000;
      throw http.ClientException('no line');
    };
    await confirm(t);
    expect(tries, 1, reason: unseen);
    expect(server.posts, isEmpty);
    expect(submit, findsOneWidget);
    expect(find.textContaining('Cancelling now costs'), findsOneWidget);
    await close(t);
  });

  // The first cancel arrived and its answer was lost; the free time ends and
  // the rider confirms again, now with the fee.
  for (final booked in [false, true]) {
    for (final over in ['version_mismatch', 'invalid_transition']) {
      testWidgets('confirmed again with the fee, the ride is already cancelled '
          '(${booked ? 'booked' : 'live'}, $over): taken quietly', (t) async {
        var now = DateTime.now();
        WaitingForDriver.cancelFeeClock = () => now;
        await open(
          t,
          booked: booked,
          onHome: true,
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
        server
          ..overCode = over
          ..readFails = (() => true)
          ..answersLost = true;
        await openCancelViaMenu(t);
        await settle(t, 10);
        await confirm(t);
        expect(server.trip.status, 'cancelled_by_rider');
        expect(await PendingCancelStore.all(), hasLength(1));
        expect(find.byType(WaitingForDriver), findsOneWidget);

        now = now.add(const Duration(minutes: 2));
        server.answersLost = false;
        final first = server.sent.last;
        await openCancelViaMenu(t);
        await settle(t, 10);
        expect(find.textContaining('Cancelling now costs'), findsOneWidget);
        await confirm(t);
        expect(
          find.text('This ride can no longer be cancelled.'),
          findsNothing,
          reason: 'it is cancelled',
        );
        expect(find.byType(WaitingForDriver), findsNothing);
        expect(find.text('root'), findsOneWidget);
        expect(server.sent.last.body, isNot(first.body));
        expect(server.sent.last.key, isNot(first.key));
        expect(AppScope.instance.ride.status, RideStatus.cancelledByRider);
        expect(server.trip.charged, 0);
        expect(await PendingCancelStore.all(), isEmpty);
        await close(t);
      });
    }
  }

  test('a kept cancel has a new key for another fee, and only then', () async {
    Future<PendingCancel> again(Money? fee) => PendingCancelStore.enqueue(
      rideId: _id,
      reasonId: 'plans_changed',
      expectedVersion: 4,
      feeShown: fee,
    );
    final free = await again(null);
    final alsoFree = await again(const Money(0));
    expect(alsoFree.body(), free.body());
    expect(alsoFree.idempotencyKey, free.idempotencyKey);
    final fee = await again(const Money(5000));
    expect(fee.body(), isNot(free.body()));
    expect(fee.idempotencyKey, isNot(free.idempotencyKey));
    expect((await again(const Money(5000))).idempotencyKey, fee.idempotencyKey);
    final less = await again(const Money(3000));
    expect(less.idempotencyKey, isNot(fee.idempotencyKey));
  });

  testWidgets('control: the driver cancelled meanwhile: nothing is sent or '
      'asked', (t) async {
    await open(t);
    await cancelOffline(t);
    server.trip
      ..fee = 5000
      ..status = 'cancelled_by_driver'
      ..version += 1;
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
