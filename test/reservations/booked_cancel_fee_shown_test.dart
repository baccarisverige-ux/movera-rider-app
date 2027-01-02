// A booked ride is cancelled only for a fee the rider was shown, also when
// the free time ends while the question is open: on its own page, on its
// live page and while a driver is being searched for it. Real pages, real
// repository; the server takes the fee of the moment the cancel arrives.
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
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/open_cancel_via_menu.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _id = 'trp_booked_01';

class _Server {
  String status = 'requested';

  /// The app's ride session lives on between the tests: each ride is newer.
  static int last = 0;
  int version = last += 10;
  int fee = 0;
  bool says = true;
  bool online = true;
  int? charged;
  int posts = 0;
  final shownFees = <Object?>[];

  /// Every cancel's key and body, and the answers the server keeps: a key
  /// again with another body is refused, without the ride.
  final sent = <({String key, String body})>[];
  final _stored = <String, ({String body, String answer})>{};

  /// A cancel arrives and counts, but its answer never reaches the phone.
  bool answersLost = false;
  bool readsFail = false;
  String overCode = 'version_mismatch';

  /// Free until then, 50 kr from then on, as the ride says it.
  DateTime? freeUntil;

  /// Every read of the ride hangs until [freed] completes, and then brings
  /// the ride as it was when it was asked.
  bool hangs = false;
  final freed = Completer<void>();

  /// Called when a cancel arrives, before it is answered.
  void Function()? onPost;
  final at = DateTime.now().toUtc().add(const Duration(minutes: 62));

  Map<String, Object?> money(int minor) => {
    'amountMinor': minor,
    'currency': 'SEK',
  };

  Map<String, Object?> get trip => {
    'tripId': _id,
    'kind': 'scheduled',
    'status': status,
    'version': version,
    'categoryId': 'economy',
    'scheduledAt': at.toIso8601String(),
    'createdAt': '2026-11-05T05:00:00Z',
    'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'fare': money(24200),
    'paymentMethod': 'cash',
    if (const ['accepted', 'driver_to_pickup'].contains(status))
      'driver': {'driverId': 'drv_1', 'firstName': 'Ali'},
    if (says && !status.startsWith('cancelled'))
      'cancelPreview': {
        'feeNow': money(fee),
        'kind': 'cancel',
        if (freeUntil case final until?) ...{
          'freeUntil': until.toUtc().toIso8601String(),
          'feeAfterFree': money(5000),
        },
      },
    if (status.startsWith('cancelled'))
      'cancellation': {
        'actor': 'rider',
        'feeKind': 'cancel',
        'fee': charged == 0 ? null : money(charged!),
      },
  };

  http.Response _json(Object body, [int code = 200]) => http.Response(
    jsonEncode(body),
    code,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> call(http.Request r) async {
    if (!online || (readsFail && r.method == 'GET')) {
      throw http.ClientException('no line');
    }
    if (r.method != 'POST' || !r.url.path.endsWith('/cancel')) return _on(r);
    final key = r.headers['Idempotency-Key']!;
    final before = _stored[key];
    final http.Response answer;
    if (before == null) {
      answer = await _on(r);
      if (answer.statusCode == 200) {
        _stored[key] = (body: r.body, answer: answer.body);
      }
    } else if (before.body == r.body) {
      answer = _json(jsonDecode(before.answer) as Object);
    } else {
      answer = _json({
        'code': 'conflict',
        'message': '',
        'reason': 'idempotency_key_reused',
      }, 409);
    }
    sent.add((key: key, body: r.body));
    if (answersLost) throw http.ClientException('no answer');
    return answer;
  }

  Future<http.Response> _on(http.Request r) async {
    final path = r.url.path;
    if (r.method == 'POST' && path.endsWith('/cancel')) {
      posts++;
      onPost?.call();
      final shown = (jsonDecode(r.body) as Map)['shownFee'] as Map?;
      shownFees.add(shown);
      if (jsonDecode(r.body)['expectedVersion'] != version) {
        return _json({
          'code': status.startsWith('cancelled')
              ? overCode
              : 'version_mismatch',
          'message': '',
          'projection': trip,
        }, 409);
      }
      if (shown != null &&
          fee > 0 &&
          (shown['currency'] != 'SEK' || fee > (shown['amountMinor'] as int))) {
        return _json({
          'code': 'conflict',
          'message': '',
          'reason': 'cancel_fee_changed',
          // Not the whole ride: only the fee and the version are for the app.
          'projection': {
            'tripId': _id,
            'status': status,
            'version': version,
            'cancelPreview': {'feeNow': money(fee), 'kind': 'cancel'},
          },
        }, 409);
      }
      charged = fee;
      status = 'cancelled_by_rider';
      version++;
      return _json(trip);
    }
    if (path.endsWith('/rider/trips')) {
      return _json({
        'items': [trip],
        'nextCursor': null,
      });
    }
    if (hangs && path.contains(_id)) {
      final then = _json(trip);
      await freed.future;
      return then;
    }
    return path.contains(_id) ? _json(trip) : _json({});
  }
}

class _Realtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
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
  void dispose() => unawaited(c.close());
}

Future<ApiClient> _api(_Server server) async {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final tokens = MemoryTokenStore();
  await tokens.save(
    access: '${part({'alg': 'none'})}.${part({'sub': 'rider_1'})}.x',
    refresh: 'refresh',
  );
  return ApiClient(env: _env, client: MockClient(server.call), tokens: tokens);
}

void main() {
  late _Server server;
  late ApiClient api;
  late ReservationController c;

  const unseen = 'sent for a fee the rider was not shown';
  final submit = find.byKey(const ValueKey('cancel-reason-submit'));
  final sure = find.byKey(const ValueKey('reservation-cancel-confirm'));

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
    LiveDataOnly.on = true;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    server = _Server();
    api = await _api(server);
  });
  tearDown(() => LiveDataOnly.on = false);

  Future<void> settle(WidgetTester t, [int n = 25]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(390, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> read(WidgetTester t) async {
    c = ReservationController(
      store: ApiReservationRepository(api: api),
      environment: _env,
    );
    await t.runAsync(() => c.hydrate(always: true));
  }

  /// The sheet's own closing (0.3 s), the limit of one fee read (3 s), and
  /// then only the frames that show it: no time passes in them.
  Future<void> limit(WidgetTester t) async {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await settle(t, 6);
    await t.pump(const Duration(seconds: 3));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump();
    }
  }

  Future<void> answer(WidgetTester t) async {
    if (sure.evaluate().isNotEmpty) {
      await t.tap(sure);
      await settle(t, 12);
    }
    await t.ensureVisible(submit);
    await t.pump();
    await t.tap(submit);
    await settle(t);
  }

  group('the booked ride\'s page', () {
    Future<void> ask(WidgetTester t) async {
      phone(t);
      await read(t);
      await t.pumpWidget(
        MaterialApp(
          home: UpcomingReservationPage(reservationId: _id, controller: c),
        ),
      );
      await settle(t, 4);
      await t.tap(find.text('Cancel reservation'));
      await settle(t, 12);
      expect(sure, findsOneWidget);
    }

    testWidgets('the free time ends while the question is open: asked again '
        'with the fee; confirmed: one cancel with it', (t) async {
      await ask(t);
      server.fee = 5000;
      await answer(t);
      expect(server.posts, 0, reason: unseen);
      expect(sure, findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await answer(t);
      expect(server.posts, 1);
      expect(server.charged, 5000);
      expect(sure, findsNothing);
      await close(t);
    });

    testWidgets('asked again and closed: still booked', (t) async {
      await ask(t);
      server.fee = 5000;
      await answer(t);
      expect(server.posts, 0, reason: unseen);
      Navigator.of(t.element(sure)).pop();
      await settle(t);
      expect(server.posts, 0);
      expect(server.status, 'requested');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Cancel reservation'), findsOneWidget);
      await close(t);
    });

    testWidgets('the ride no longer says its fee: nothing is sent, the page '
        'says it is still booked', (t) async {
      await ask(t);
      server
        ..fee = 5000
        ..says = false;
      await answer(t);
      expect(server.posts, 0, reason: unseen);
      expect(
        find.text("Couldn't cancel. Your ride is still booked — try again."),
        findsOneWidget,
      );
      expect(server.status, 'requested');
      await close(t);
    });

    testWidgets('the ride changes while the cancel is on its way and costs '
        'more: not sent again, asked again', (t) async {
      await ask(t);
      server.onPost = () {
        server
          ..onPost = null
          ..version += 1
          ..fee = 5000;
      };
      await answer(t);
      expect(server.charged, isNull, reason: unseen);
      expect(server.posts, 1);
      expect(sure, findsOneWidget);
      await answer(t);
      expect(server.charged, 5000);
      await close(t);
    });

    testWidgets('the fee starts after the ride was read: refused, asked again '
        'with it; confirmed: one cancel', (t) async {
      await ask(t);
      server.onPost = () => server.fee = 5000;
      await answer(t);
      expect(server.charged, isNull, reason: unseen);
      expect(server.shownFees, [server.money(0)]);
      expect(sure, findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await answer(t);
      expect((server.posts, server.charged), (2, 5000));
      expect(server.shownFees.last, server.money(5000));
      await close(t);
    });

    testWidgets('the refusal is not the whole ride: kept as it was', (t) async {
      await ask(t);
      final ride = c.byId(_id)!.toJson();
      server.onPost = () => server.fee = 5000;
      await answer(t);
      expect(sure, findsOneWidget);
      expect(c.byId(_id)!.toJson(), ride);
      await close(t);
    });

    testWidgets('a ride that never says its fee: the refusal says it, asked '
        'with it; confirmed: one cancel', (t) async {
      server
        ..says = false
        ..fee = 5000;
      await ask(t);
      await answer(t);
      expect(server.charged, isNull, reason: unseen);
      expect(sure, findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await answer(t);
      expect((server.posts, server.charged), (2, 5000));
      expect(server.shownFees.last, server.money(5000));
      await close(t);
    });

    testWidgets('it changes twice on its way, then the fee starts: asked again '
        'with it', (t) async {
      await ask(t);
      var changes = 0;
      server.onPost = () {
        changes++;
        changes < 3 ? server.version += 1 : server.fee = 5000;
      };
      await answer(t);
      expect(server.charged, isNull, reason: unseen);
      expect(changes, 3);
      expect(sure, findsOneWidget);
      await answer(t);
      expect(server.charged, 5000);
      await close(t);
    });

    testWidgets('it changes twice on its way at the same fee: read again and '
        'sent once more, cancelled', (t) async {
      await ask(t);
      var changes = 0;
      server.onPost = () {
        if (++changes < 3) server.version += 1;
      };
      await answer(t);
      expect((server.posts, server.charged), (3, 0));
      await close(t);
    });

    testWidgets('control: it changes on its way at the same fee: sent once '
        'more, cancelled', (t) async {
      await ask(t);
      server.onPost = () {
        server
          ..onPost = null
          ..version += 1;
      };
      await answer(t);
      expect((server.posts, server.charged), (2, 0));
      await close(t);
    });

    testWidgets('control: free and still free', (t) async {
      await ask(t);
      await answer(t);
      expect((server.posts, server.charged), (1, 0));
      await close(t);
    });

    for (final now in [5000, 3000]) {
      testWidgets('control: 50 kr shown, ${now ~/ 100} kr now', (t) async {
        server.fee = 5000;
        await ask(t);
        server.fee = now;
        await answer(t);
        expect((server.posts, server.charged), (1, now));
        await close(t);
      });
    }

    for (final fee in [0, 5000]) {
      testWidgets('the line hangs, ${fee ~/ 100} kr shown: his yes leaves '
          'within 3 s; the late answer does not bring the ride back', (
        t,
      ) async {
        server.fee = fee;
        await ask(t);
        server.hangs = true;
        await t.tap(sure);
        await settle(t, 12);
        await t.ensureVisible(submit);
        await t.pump();
        await t.tap(submit);
        await limit(t);
        expect((server.posts, server.charged), (1, fee));
        await settle(t, 4);
        expect(c.byId(_id)!.status, ReservationStatus.cancelled);
        server.freed.complete();
        await settle(t, 4);
        expect(c.byId(_id)!.status, ReservationStatus.cancelled);
        await close(t);
      });
    }

    testWidgets('control: no line: nothing is cancelled', (t) async {
      await ask(t);
      server.online = false;
      await answer(t);
      expect(server.posts, 0);
      expect(server.status, 'requested');
      expect(sure, findsNothing);
      await close(t);
    });
  });

  group('the booked ride\'s live page', () {
    Future<void> open(WidgetTester t) async {
      phone(t);
      server.status = 'driver_to_pickup';
      await read(t);
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('root')),
        ),
      );
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => ReservationLiveRide.pageFor(
              c.byId(_id)!,
              controller: c,
              payInCarOffered: () async => true,
            ),
          ),
        ),
      );
      await settle(t, 10);
    }

    Future<void> ask(WidgetTester t) async {
      await open(t);
      await openCancelViaMenu(t);
      await settle(t, 10);
      expect(submit, findsOneWidget);
    }

    testWidgets('the fee starts while the question is open: asked again; '
        'confirmed: one cancel with it', (t) async {
      await ask(t);
      server.fee = 5000;
      await answer(t);
      expect(server.posts, 0, reason: unseen);
      expect(sure, findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await answer(t);
      expect((server.posts, server.charged), (1, 5000));
      await close(t);
    });

    testWidgets('asked again and closed: the ride goes on, and its page can '
        'ask again', (t) async {
      await ask(t);
      server.fee = 5000;
      await answer(t);
      expect(server.posts, 0, reason: unseen);
      Navigator.of(t.element(sure)).pop();
      await settle(t);
      expect(server.status, 'driver_to_pickup');
      expect(find.byType(SnackBar), findsNothing);
      await openCancelViaMenu(t);
      await settle(t, 10);
      expect(submit, findsOneWidget);
      await close(t);
    });

    testWidgets('control: the same fee', (t) async {
      server.fee = 5000;
      await ask(t);
      await answer(t);
      expect((server.posts, server.charged), (1, 5000));
      await close(t);
    });

    for (final fee in [0, 5000]) {
      testWidgets('the page said "no fee" by itself (the driver is not on the '
          'way to him), ${fee ~/ 100} kr now: '
          '${fee == 0 ? 'cancelled' : 'asked first'}', (t) async {
        await open(t);
        final page = t.widget<WaitingForDriver>(find.byType(WaitingForDriver));
        server.fee = fee;
        unawaited(
          page.onCancel!(t.element(find.byType(WaitingForDriver)), null)
              .catchError((Object _) {}),
        );
        await settle(t);
        if (fee > 0) {
          expect(server.posts, 0, reason: unseen);
          expect(sure, findsOneWidget);
          await answer(t);
        }
        expect((server.posts, server.charged), (1, fee));
        await close(t);
      });
    }

    testWidgets('the page said "no fee" by itself for a ride that names none: '
        'cancelled', (t) async {
      server.says = false;
      await open(t);
      final page = t.widget<WaitingForDriver>(find.byType(WaitingForDriver));
      Object? refused;
      unawaited(
        page.onCancel!(t.element(find.byType(WaitingForDriver)), null)
            .catchError((Object error) => refused = error),
      );
      await settle(t);
      expect(refused, isNull);
      expect((server.posts, server.charged), (1, 0));
      await close(t);
    });
  });

  group('a driver is being searched for the booked ride', () {
    late _Realtime realtime;
    late DateTime now;

    setUp(() {
      realtime = _Realtime();
      now = DateTime.now();
      FindingDrivers.cancelFeeClock = () => now;
    });
    tearDown(() {
      FindingDrivers.cancelFeeClock = DateTime.now;
      realtime.dispose();
    });

    Future<void> ask(
      WidgetTester t, {
      bool step = false,
      bool hangs = false,
      bool saysBooked = true,
    }) async {
      phone(t);
      server.status = 'searching';
      AppScope.instance.ride
        ..rideId = _id
        ..status = RideStatus.findingDriver
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..observeProjection(server.trip.cast());
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (_, _) => MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(body: Text('root')),
          ),
        ),
      );
      unawaited(
        nav.currentState!.push(
          RideStageTransition(
            FindingDrivers(
              pickupAddress: 'Sergels torg',
              destinationAddress: 'Medborgarplatsen',
              pickupPosition: const LatLng(59.3326, 18.0649),
              destinationPosition: const LatLng(59.3143, 18.0735),
              rideType: 'Movera',
              price: 242,
              paymentMethod: 'Cash',
              realtime: realtime,
              controller: FindingDriverController(realtime: realtime, api: api),
            ),
            settings: const RouteSettings(name: AppRoutes.findingDriver),
          ),
        ),
      );
      await settle(t, 8);
      realtime.c.add(
        RideRealtimeEvent(
          tripId: _id,
          status: RideStatus.findingDriver,
          sequence: 0,
          payload: {
            wholeProjectionKey: true,
            if (saysBooked) bookedPickupAtKey: server.at.toIso8601String(),
            if (server.says)
              cancelPreviewKey: {
                'feeNow': server.money(server.fee),
                'kind': 'cancel',
                if (step) ...{
                  'freeUntil': now
                      .add(const Duration(minutes: 2))
                      .toUtc()
                      .toIso8601String(),
                  'feeAfterFree': server.money(5000),
                },
              },
          },
        ),
      );
      await settle(t, 4);
      server.hangs = hangs;
      await openCancelViaMenu(t);
      hangs ? await limit(t) : await settle(t, 10);
      expect(find.text('Cancel ride?'), findsOneWidget);
    }

    final go = find.byKey(const ValueKey('cancel-ride-confirm'));

    Future<void> press(WidgetTester t) async {
      await t.ensureVisible(go);
      await t.pump();
      await t.tap(go);
      await settle(t);
    }

    testWidgets('the free time ends while the question is open: asked again '
        'with the fee', (t) async {
      await ask(t, step: true);
      now = now.add(const Duration(minutes: 3));
      server.fee = 5000;
      await press(t);
      expect(server.posts, 0, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await press(t);
      expect((server.posts, server.charged), (1, 5000));
      await close(t);
    });

    testWidgets('the fee started and the phone was not told: asked again', (
      t,
    ) async {
      await ask(t);
      server.fee = 5000;
      await press(t);
      expect(server.posts, 0, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await press(t);
      expect((server.posts, server.charged), (1, 5000));
      await close(t);
    });

    testWidgets('the fee starts after the ride was read: refused, asked again '
        'with it', (t) async {
      await ask(t);
      server.onPost = () => server.fee = 5000;
      await press(t);
      expect(server.charged, isNull, reason: unseen);
      expect(server.shownFees, [server.money(0)]);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await press(t);
      expect((server.posts, server.charged), (2, 5000));
      await close(t);
    });

    testWidgets('the page does not know yet that it is a booked ride: refused, '
        'asked again with the fee; confirmed: one cancel', (t) async {
      server.fee = 5000;
      await ask(t, saysBooked: false);
      await press(t);
      expect(server.charged, isNull, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      expect(find.textContaining('50'), findsWidgets);
      await press(t);
      expect((server.posts, server.charged), (2, 5000));
      expect(server.shownFees.last, server.money(5000));
      await close(t);
    });

    testWidgets('the same, asked again and closed: the ride goes on; asked '
        'later it says the fee', (t) async {
      server.fee = 5000;
      await ask(t, saysBooked: false);
      await press(t);
      Navigator.of(t.element(go)).pop();
      await settle(t);
      expect(server.charged, isNull, reason: unseen);
      expect(server.status, 'searching');
      await openCancelViaMenu(t);
      await settle(t, 10);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await close(t);
    });

    testWidgets('a ride that never says its fee: the refusal says it, asked '
        'with it', (t) async {
      server
        ..says = false
        ..fee = 5000;
      await ask(t);
      await press(t);
      expect(server.charged, isNull, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await press(t);
      expect(server.charged, 5000);
      await close(t);
    });

    testWidgets('the line hangs: the question is there within 3 s, his yes '
        'leaves within 3 s', (t) async {
      await ask(t, hangs: true);
      await settle(t, 10);
      await t.ensureVisible(go);
      await t.pump();
      await t.tap(go);
      await limit(t);
      expect((server.posts, server.charged), (1, 0));
      server.freed.complete();
      await settle(t);
      await close(t);
    });

    testWidgets('a ride that never says its fee can still be cancelled', (
      t,
    ) async {
      server.says = false;
      await ask(t);
      await press(t);
      expect(server.posts, 1);
      expect(await PendingCancelStore.all(), isEmpty);
      await close(t);
    });

    testWidgets('kept without a line, the fee started: not sent, asked again', (
      t,
    ) async {
      await ask(t);
      server.online = false;
      await press(t);
      expect(await PendingCancelStore.all(), hasLength(1));
      server
        ..online = true
        ..fee = 5000;
      await t.runAsync(
        () => FindingDriverController.flushPendingCancels(api: api),
      );
      await settle(t);
      expect(server.posts, 0, reason: unseen);
      expect(find.textContaining('Cancelling now costs'), findsOneWidget);
      await close(t);
    });

    for (final over in ['version_mismatch', 'invalid_transition']) {
      testWidgets('confirmed again with the fee, the ride is already cancelled '
          '($over): taken quietly', (t) async {
        server.freeUntil = now.add(const Duration(minutes: 2));
        await ask(t, step: true);
        server
          ..overCode = over
          ..readsFail = true
          ..answersLost = true;
        await press(t);
        expect(server.status, 'cancelled_by_rider');
        expect(await PendingCancelStore.all(), hasLength(1));

        now = now.add(const Duration(minutes: 3));
        server.answersLost = false;
        final first = server.sent.last;
        await openCancelViaMenu(t);
        await settle(t, 10);
        expect(find.textContaining('Cancelling now costs'), findsOneWidget);
        await press(t);
        expect(
          find.textContaining('A driver already accepted your ride'),
          findsNothing,
          reason: 'it is cancelled',
        );
        await t.tap(find.byKey(const ValueKey('cancelled-home')));
        await settle(t);
        expect(find.byType(FindingDrivers), findsNothing);
        expect(find.text('root'), findsOneWidget);
        expect(server.sent.last.body, isNot(first.body));
        expect(server.sent.last.key, isNot(first.key));
        expect(AppScope.instance.ride.status, RideStatus.cancelledByRider);
        expect(server.charged, 0);
        expect(await PendingCancelStore.all(), isEmpty);
        await close(t);
      });
    }

    testWidgets('control: kept without a line, the fee he was shown: sent', (
      t,
    ) async {
      server.fee = 5000;
      await ask(t);
      server.online = false;
      await press(t);
      server.online = true;
      await t.runAsync(
        () => FindingDriverController.flushPendingCancels(api: api),
      );
      await settle(t);
      expect((server.posts, server.charged), (1, 5000));
      await close(t);
    });
  });
}
