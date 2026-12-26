// What the rider answered on a Ride check stays on the phone until the
// server says it kept it (`detailsStored`, contract 0.18.285), and is sent
// again until then.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/app/bootstrap.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/lifecycle/app_lifecycle.dart';
import 'package:movera_rider/app/signed_in_loads.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/features/ride_booking/application/rider_trip_watch.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check_questions.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.staging.movera.example',
);

void main() {
  late List<http.Request> sent;

  /// The next answers' status; 200 when empty.
  late List<int> statuses;

  /// Every answer while set (0 = no connection).
  int? always;
  late bool stored;
  late DateTime now;
  Completer<void>? hold;
  late int open;
  late int mostOpen;

  setUp(() {
    sent = [];
    statuses = [];
    always = null;
    stored = true;
    hold = null;
    open = 0;
    mostOpen = 0;
    now = DateTime.now().toUtc();
    SharedPreferences.setMockInitialValues({});
    SafetyController.resetShared();
  });

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;
  String key(http.Request r) => r.headers['Idempotency-Key']!;
  List<http.Request> answers() => [
    for (final r in sent)
      if (body(r)['details'] != null) r,
  ];

  ApiClient api() => ApiClient(
    env: _env,
    client: MockClient((request) async {
      sent.add(request);
      open++;
      if (open > mostOpen) mostOpen = open;
      try {
        final wait = hold;
        if (wait != null) await wait.future;
        final asked = jsonDecode(request.body) as Map<String, dynamic>;
        final status =
            always ?? (statuses.isEmpty ? 200 : statuses.removeAt(0));
        if (status == 0) throw http.ClientException('no connection');
        return http.Response(
          jsonEncode(
            status == 200
                ? {
                    'checkId': asked['checkId'],
                    'tripId': 'trp_0001',
                    'receivedAt': '2026-12-26T10:00:01Z',
                    if (asked['answer'] != null) 'answer': asked['answer'],
                    if (asked['answer'] == 'need_help')
                      'incidentId': 'inc_0007',
                    if (stored && asked['details'] != null)
                      'detailsStored': true,
                  }
                : {
                    'code': switch (status) {
                      404 => 'trip_not_found',
                      409 => 'invalid_transition',
                      _ => 'unavailable',
                    },
                    'message': 'x',
                    'requestId': 'r',
                    'retryable': status >= 500,
                  },
          ),
          status,
        );
      } finally {
        open--;
      }
    }),
  );

  /// The app's store on what the phone holds: a second one is the app
  /// started again.
  SafetyStore startApp() {
    final store = SafetyStore(
      local: PreferencesSafetyLocalDataSource(),
      remote: const UnservedSafetyRemoteDataSource(),
      rideCheckReporter: RideCheckReporter(
        api(),
        sleep: (_) async {},
        locate: () async =>
            SosPosition(lat: 59.33, lng: 18.06, accuracyM: 12, at: now),
      ),
      clock: () => now,
    );
    addTearDown(SafetyController.resetShared);
    return store;
  }

  Future<RideCheckController> card(
    SafetyStore store,
    RideCheckTrigger trigger, {
    String trip = 'trp_0001',
    bool settle = true,
  }) async {
    final safety = SafetyController(
      session: store,
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      audio: SafetyAudioService(store: store),
    );
    await safety.load();
    final rideCheck = RideCheckController.forSafety(safety);
    addTearDown(rideCheck.dispose);
    final opened = rideCheck.open(trigger, rideId: trip);
    if (!settle) {
      unawaited(opened);
      return rideCheck;
    }
    await opened;
    await rideCheck.settle();
    return rideCheck;
  }

  Future<String> phone() async {
    final prefs = await SharedPreferences.getInstance();
    return [for (final k in prefs.getKeys()) '$k=${prefs.get(k)}'].join('\n');
  }

  /// The rider answers "asked to leave the car" and Done.
  Future<void> answer(
    SafetyStore store, [
    RideCheckTrigger trigger = RideCheckTrigger.droppedFar,
  ]) async {
    final rideCheck = await card(store, trigger);
    rideCheck
      ..chooseRow(RideCheckRowId.askedToLeave)
      ..done();
    await rideCheck.settle();
  }

  test('not sent at Done: sent again, the same key and body', () async {
    final store = startApp();
    always = 503;
    await answer(store);
    final first = answers().first;
    expect(answers(), hasLength(4), reason: 'the quick tries');
    sent.clear();
    always = null;

    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single), body(first));
    expect(body(sent.single)['details'], {'reasonCode': 'asked_to_leave'});
    expect(key(sent.single), key(first));
    // Kept by the server now: nothing more goes out.
    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
  });

  test('the app is closed in between: still sent, once', () async {
    always = 0;
    await answer(startApp());
    final first = answers().first;
    sent.clear();
    always = null;

    final again = startApp();
    await again.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single), body(first));
    expect(key(sent.single), key(first));

    sent.clear();
    await startApp().sendUnsentRideChecks();
    expect(sent, isEmpty);
  });

  test('the follow-up answers after a red row are sent again too', () async {
    final store = startApp();
    final rideCheck = await card(store, RideCheckTrigger.longStop);
    rideCheck.chooseRow(RideCheckRowId.accident);
    await rideCheck.settle();
    expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
    always = 503;
    rideCheck
      ..choose('anyone_hurt', RideCheckOptionId.no)
      ..done();
    await rideCheck.settle();
    sent.clear();
    always = null;

    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single)['answer'], 'need_help');
    expect(body(sent.single)['details'], {
      'reasonCode': 'accident',
      'answers': [
        {'questionId': 'anyone_hurt', 'optionId': 'no'},
      ],
    });
  });

  test('a receipt without detailsStored: kept, tried again later with a new '
      'key', () async {
    final store = startApp();
    stored = false;
    await answer(store);
    final first = answers().single;
    sent.clear();

    stored = true;
    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single), body(first));
    // The server answers a used key with its old receipt.
    expect(key(sent.single), isNot(key(first)));
    now = now.add(const Duration(hours: 1));
    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
  });

  for (final status in [404, 409]) {
    test('a final $status ends it', () async {
      final store = startApp();
      always = 503;
      await answer(store);
      expect(await phone(), contains('"unsent"'));
      sent.clear();
      always = status;
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
      sent.clear();
      always = null;
      await store.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, isEmpty);
      expect(await phone(), isNot(contains('"unsent"')));
    });
  }

  test('days later it is still sent: only the server ends it', () async {
    final store = startApp();
    always = 0;
    await answer(store);
    sent.clear();
    always = null;
    now = now.add(const Duration(days: 3));
    await startApp().sendUnsentRideChecks();
    expect(sent, hasLength(1));
  });

  test('signing out erases what was not sent, also one on its way', () async {
    always = 503;
    SafetyController.resetShared();
    final store = startApp();
    SafetyStore.sharedForTest = store;
    await answer(store);
    expect(await phone(), contains('asked_to_leave'));
    sent.clear();
    always = null;
    stored = false;
    hold = Completer<void>();
    final onItsWay = store.sendUnsentRideChecks();
    await pumpEventQueue();
    expect(sent, hasLength(1));

    await UserDataWipe.run();
    hold!.complete();
    hold = null;
    await onItsWay;
    await pumpEventQueue();
    expect(await phone(), isNot(contains('asked_to_leave')));
    sent.clear();
    now = now.add(const Duration(hours: 1));
    await store.sendUnsentRideChecks();
    await startApp().sendUnsentRideChecks();
    expect(sent, isEmpty);
  });

  test('two checks go in the order they were answered', () async {
    final store = startApp();
    always = 0;
    await answer(store);
    now = now.add(const Duration(minutes: 1));
    final rideCheck = await card(store, RideCheckTrigger.offRoute);
    rideCheck
      ..chooseRow(RideCheckRowId.somethingElse)
      ..setNote('The road was closed')
      ..done();
    await rideCheck.settle();
    sent.clear();

    // No connection: the second does not go before the first.
    await store.sendUnsentRideChecks();
    expect(sent.map((r) => body(r)['details']['reasonCode']), [
      'asked_to_leave',
    ]);
    sent.clear();
    always = null;
    await store.sendUnsentRideChecks();
    expect(sent.map((r) => body(r)['details']['reasonCode']), [
      'asked_to_leave',
      'something_else',
    ]);
  });

  test('never two sends of the same answers at once', () async {
    final store = startApp();
    final rideCheck = await card(store, RideCheckTrigger.droppedFar);
    sent.clear();
    mostOpen = 0;
    hold = Completer<void>();
    rideCheck
      ..chooseRow(RideCheckRowId.askedToLeave)
      ..done();
    await pumpEventQueue();
    final both = Future.wait([
      store.sendUnsentRideChecks(),
      store.sendUnsentRideChecks(),
    ]);
    await pumpEventQueue();
    expect(sent, hasLength(1));
    hold!.complete();
    hold = null;
    await rideCheck.settle();
    await both;
    expect(mostOpen, 1);
    expect(sent, hasLength(1));
  });

  test('sent again by itself, after a pause that grows', () async {
    // The pauses the app plans, run by hand.
    final planned = <_Planned>[];
    await runZoned(
      () async {
        final store = startApp();
        always = 0;
        await answer(store);
        final waited = <int>[];
        Future<void> pass() async {
          final next = planned.lastWhere((timer) => timer.isActive);
          expect(planned.where((timer) => timer.isActive), hasLength(1));
          waited.add(next.duration.inSeconds);
          now = now.add(next.duration);
          sent.clear();
          next.fire();
          await pumpEventQueue();
          expect(sent, hasLength(1));
        }

        for (var i = 0; i < 7; i++) {
          await pass();
        }
        expect(waited, [5, 10, 20, 40, 60, 60, 60]);
        expect(waited.take(5), [
          for (final pause in SosSender.backgroundDelays) pause.inSeconds,
        ]);
        always = null;
        await pass();
        expect(planned.where((timer) => timer.isActive), isEmpty);
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, run) {
          if (duration < const Duration(seconds: 5) ||
              duration > const Duration(seconds: 60)) {
            return parent.createTimer(zone, duration, run);
          }
          final timer = _Planned(duration, run);
          planned.add(timer);
          return timer;
        },
      ),
    );
  });

  test(
    'a plain OK that did not arrive is sent again until any receipt',
    () async {
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      always = 0;
      rideCheck.imOk();
      await rideCheck.settle();
      sent.clear();
      always = null;
      stored = false;
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(body(sent.single)['answer'], 'ok');
      now = now.add(const Duration(hours: 1));
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
    },
  );

  test('a red row the server took without its details: only the details go '
      'later, never the alarm again', () async {
    final store = startApp();
    stored = false;
    final rideCheck = await card(store, RideCheckTrigger.longStop);
    rideCheck
      ..chooseRow(RideCheckRowId.accident)
      ..done();
    await rideCheck.settle();
    expect(body(sent.last)['answer'], 'need_help');
    sent.clear();
    stored = true;
    now = now.add(const Duration(minutes: 11));
    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single).containsKey('answer'), isFalse);
    expect(body(sent.single)['details'], {'reasonCode': 'accident'});
  });

  test('an alarm that never arrived is raised within 30 minutes, not later: '
      'then only what the rider said', () async {
    for (final late in [false, true]) {
      SharedPreferences.setMockInitialValues({});
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      always = 0;
      rideCheck
        ..chooseRow(RideCheckRowId.accident)
        ..done();
      await rideCheck.settle();
      sent.clear();
      always = null;
      now = now.add(Duration(minutes: late ? 31 : 29));
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(body(sent.single)['answer'], late ? isNull : 'need_help');
      expect(body(sent.single)['details'], {'reasonCode': 'accident'});
      sent.clear();
    }
  });

  test('after 30 minutes a check Movera never heard of ends without a send: '
      'it would open a case for no answer', () async {
    for (final late in [false, true]) {
      SharedPreferences.setMockInitialValues({});
      always = 0;
      final rideCheck = await card(startApp(), RideCheckTrigger.longStop);
      rideCheck
        ..chooseRow(RideCheckRowId.accident)
        ..done();
      await rideCheck.settle();
      sent.clear();
      always = null;
      now = now.add(Duration(minutes: late ? 31 : 29));
      final again = startApp();
      await again.sendUnsentRideChecks();
      if (late) {
        expect(sent, isEmpty);
        expect(await phone(), isNot(contains('"unsent"')));
      } else {
        expect(body(sent.single)['answer'], 'need_help');
      }
    }
  });

  test('a check the server asked is known, also after 30 minutes', () async {
    final store = startApp();
    final safety = SafetyController(
      session: store,
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      audio: SafetyAudioService(store: store),
    );
    await safety.load();
    final rideCheck = RideCheckController.forSafety(safety);
    addTearDown(rideCheck.dispose);
    always = 0;
    await rideCheck.openServer(
      rideId: 'trp_0001',
      checkId: 'rc_server',
      trigger: RideCheckTrigger.longStop,
    );
    rideCheck
      ..chooseRow(RideCheckRowId.accident)
      ..done();
    await rideCheck.settle();
    sent.clear();
    always = null;
    now = now.add(const Duration(minutes: 31));
    await startApp().sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(body(sent.single)['checkId'], 'rc_server');
    expect(body(sent.single).containsKey('answer'), isFalse);
    expect(body(sent.single)['details'], {'reasonCode': 'accident'});
  });

  test('112 alone, not arrived: not raised as a new alarm later', () async {
    final store = startApp();
    final rideCheck = await card(store, RideCheckTrigger.longStop);
    always = 0;
    await rideCheck.call112();
    rideCheck.done();
    await rideCheck.settle();
    sent.clear();
    always = null;
    now = now.add(const Duration(minutes: 31));
    await store.sendUnsentRideChecks();
    expect(sent, isEmpty);
    expect(await phone(), isNot(contains('"unsent"')));
  });

  test('another trip: the answers still go to their own trip', () async {
    final store = startApp();
    always = 0;
    await answer(store);
    sent.clear();
    always = null;
    final next = await card(store, RideCheckTrigger.longStop, trip: 'trp_0002');
    sent.clear();
    await store.sendUnsentRideChecks();
    expect(sent, hasLength(1));
    expect(sent.single.url.path, contains('/trips/trp_0001/ride-check'));
    // The card of this trip is untouched, and so are its answers.
    expect(next.session?.rideId, 'trp_0002');
    next
      ..chooseRow(RideCheckRowId.carBrokeDown)
      ..done();
    await next.settle();
    expect(sent, hasLength(2));
    expect(sent.last.url.path, contains('/trips/trp_0002/ride-check'));
    expect(body(sent.last)['checkId'], isNot(body(sent.first)['checkId']));
  });

  test('nothing kept: the app start asks the server nothing', () async {
    await startApp().sendUnsentRideChecks();
    expect(sent, isEmpty);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  group('sent again when', () {
    late SafetyStore store;

    Future<void> kept() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      always = 0;
      store = startApp();
      await answer(store);
      SafetyStore.sharedForTest = store;
      sent.clear();
      always = null;
    }

    Future<void> goesOnce() async {
      for (var i = 0; i < 50 && sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(answers(), hasLength(1));
    }

    test('the app opens with a session', () async {
      await kept();
      await startServerReads();
      await goesOnce();
    });

    test('the app comes back', () async {
      await kept();
      AppLifecycleObserver().didChangeAppLifecycleState(
        AppLifecycleState.resumed,
      );
      await goesOnce();
    });

    test('the phone is online again', () async {
      await kept();
      final config = ApiRiderConfigRepository(
        api: api(),
        cache: MemoryRiderConfigCache(),
      );
      final watch = RiderTripWatch(
        showsHome: () => false,
        adopt: () async {},
        bookedOnTheWay: () async => false,
        refreshBooked: () async {},
        pollEvery: const Duration(hours: 1),
      );
      addTearDown(watch.stop);
      addTearDown(config.dispose);
      wireTripWatch(config, watch);
      for (final tap in config.reconnectTaps) {
        tap();
      }
      await goesOnce();
    });
  });

  group('the report that the card is shown', () {
    List<http.Request> shown() => [
      for (final r in sent)
        if (body(r)['answer'] == null && body(r)['details'] == null) r,
    ];

    test('did not arrive: sent again, also after a restart, once', () async {
      always = 0;
      await card(startApp(), RideCheckTrigger.longStop);
      expect(shown(), hasLength(4), reason: 'the quick tries');
      final first = shown().first;
      sent.clear();
      always = null;
      now = now.add(const Duration(minutes: 29));
      final again = startApp();
      await again.sendUnsentRideChecks();
      expect(shown(), hasLength(1));
      expect(body(sent.single), body(first));
      expect(key(sent.single), key(first));
      await again.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, hasLength(1));
    });

    test('is never sent more than 30 minutes after the card', () async {
      always = 0;
      final store = startApp();
      await card(store, RideCheckTrigger.longStop);
      sent.clear();
      always = null;
      now = now.add(const Duration(minutes: 31));
      await store.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, isEmpty);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('is dropped once the rider answered: only the answer goes', () async {
      always = 0;
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.droppedFar);
      rideCheck
        ..chooseRow(RideCheckRowId.askedToLeave)
        ..done();
      await rideCheck.settle();
      sent.clear();
      always = null;
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(body(sent.single)['answer'], 'ok');
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('still on its way when the rider answers: it does not come back '
        'when it fails', () async {
      final store = startApp();
      hold = Completer<void>();
      final rideCheck = await card(
        store,
        RideCheckTrigger.droppedFar,
        settle: false,
      );
      await pumpEventQueue();
      expect(shown(), hasLength(1));
      rideCheck
        ..chooseRow(RideCheckRowId.askedToLeave)
        ..done();
      await pumpEventQueue();
      always = 0;
      hold!.complete();
      hold = null;
      await rideCheck.settle();
      sent.clear();
      always = null;
      await store.sendUnsentRideChecks();
      expect(shown(), isEmpty);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('is dropped once the alarm arrived', () async {
      always = 0;
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      always = null;
      rideCheck.chooseRow(RideCheckRowId.accident);
      await rideCheck.settle();
      expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
      sent.clear();
      await store.sendUnsentRideChecks();
      expect(sent, isEmpty);
    });

    test('kept, it brings no card back and is not in the trip', () async {
      always = 0;
      await card(startApp(), RideCheckTrigger.longStop);
      final again = startApp();
      expect(await again.cachedRideCheckEvents('trp_0001'), isEmpty);
    });

    test('signing out erases it', () async {
      always = 0;
      final store = startApp();
      SafetyStore.sharedForTest = store;
      await card(store, RideCheckTrigger.longStop);
      expect(await phone(), contains('"unsent"'));
      sent.clear();
      always = null;
      await UserDataWipe.run();
      expect(await phone(), isNot(contains('"unsent"')));
      await store.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, isEmpty);
    });
  });

  group('the alarm of an open card', () {
    List<http.Request> alarms() => [
      for (final r in sent)
        if (body(r)['answer'] == 'need_help') r,
    ];

    /// "I was in an accident", and no answer from Movera.
    Future<RideCheckController> failed(SafetyStore store) async {
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      sent.clear();
      always = 503;
      rideCheck.chooseRow(RideCheckRowId.accident);
      await rideCheck.settle();
      expect(rideCheck.session?.alertState, RideCheckAlertState.failed);
      expect(alarms(), hasLength(4), reason: 'the quick tries');
      return rideCheck;
    }

    test('is on the phone before its first try', () async {
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      hold = Completer<void>();
      rideCheck.chooseRow(RideCheckRowId.accident);
      await pumpEventQueue();
      expect(alarms(), hasLength(1));
      expect(await phone(), contains(key(alarms().single)));
      hold!.complete();
      hold = null;
      await rideCheck.settle();
      expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('failed, the app closed: sent at the next start, once', () async {
      await failed(startApp());
      final first = alarms().first;
      sent.clear();
      always = null;
      now = now.add(const Duration(minutes: 29));
      final again = startApp();
      await again.sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(body(sent.single), body(first));
      expect(key(sent.single), key(first));
      await again.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, hasLength(1));
    });

    test('is no alarm any more after 30 minutes', () async {
      await failed(startApp());
      sent.clear();
      always = null;
      now = now.add(const Duration(minutes: 31));
      await startApp().sendUnsentRideChecks();
      expect(alarms(), isEmpty);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('the rider tries again: that one takes its place', () async {
      final store = startApp();
      final rideCheck = await failed(store);
      sent.clear();
      always = null;
      rideCheck.retryAlert();
      await rideCheck.settle();
      expect(alarms(), hasLength(1));
      expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
      await store.sendUnsentRideChecks();
      expect(sent, hasLength(1));
    });

    test('the final answers take its place', () async {
      final store = startApp();
      final rideCheck = await failed(store);
      rideCheck.done();
      await rideCheck.settle();
      final last = alarms().last;
      sent.clear();
      always = null;
      await startApp().sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(key(sent.single), key(last));
    });

    test('still on its way when the card is closed: the final answers stay '
        'and go after it', () async {
      final store = startApp();
      final rideCheck = await card(store, RideCheckTrigger.longStop);
      sent.clear();
      mostOpen = 0;
      hold = Completer<void>();
      rideCheck.chooseRow(RideCheckRowId.accident);
      await pumpEventQueue();
      rideCheck.done();
      await pumpEventQueue();
      expect(sent, hasLength(1));
      final alarm = key(sent.single);
      // The alarm arrives, the final answers do not.
      statuses = [200, 503, 503, 503, 503];
      hold!.complete();
      hold = null;
      await rideCheck.settle();
      expect(mostOpen, 1);
      expect(key(sent.last), isNot(alarm));
      expect(sent, hasLength(5));
      final last = key(sent.last);
      sent.clear();
      await startApp().sendUnsentRideChecks();
      expect(sent, hasLength(1));
      expect(key(sent.single), last);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('a send of its own is on its way when the rider tries again: one '
        'after the other, never two at once', () async {
      final store = startApp();
      final rideCheck = await failed(store);
      sent.clear();
      mostOpen = 0;
      always = null;
      hold = Completer<void>();
      final own = store.sendUnsentRideChecks();
      await pumpEventQueue();
      expect(sent, hasLength(1));
      rideCheck.retryAlert();
      await pumpEventQueue();
      expect(sent, hasLength(1));
      hold!.complete();
      hold = null;
      await own;
      await rideCheck.settle();
      expect(mostOpen, 1);
      expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
      expect(await phone(), isNot(contains('"unsent"')));
    });

    test('the card shows what it showed: failed until the rider tries '
        'again', () async {
      final store = startApp();
      final rideCheck = await failed(store);
      always = null;
      await store.sendUnsentRideChecks();
      expect(rideCheck.session?.alertState, RideCheckAlertState.failed);
    });

    test('signing out erases it', () async {
      final store = startApp();
      SafetyStore.sharedForTest = store;
      await failed(store);
      expect(await phone(), contains('"unsent"'));
      sent.clear();
      always = null;
      await UserDataWipe.run();
      await store.sendUnsentRideChecks();
      await startApp().sendUnsentRideChecks();
      expect(sent, isEmpty);
      expect(await phone(), isNot(contains('"unsent"')));
    });
  });
}

class _Planned implements Timer {
  _Planned(this.duration, this._run);

  final Duration duration;
  final void Function() _run;

  @override
  bool isActive = true;

  void fire() {
    isActive = false;
    _run();
  }

  @override
  void cancel() => isActive = false;

  @override
  int get tick => 0;
}
