// Safety part 2 (contract v0.12.0 §22, owner decisions 2026-10-28): on the
// contract wire a Ride check is reported to POST /rider/trips/{tripId}/
// ride-check once when the card shows (no answer) and once with the answer
// (ok | need_help), with one Idempotency-Key per report. After "I need help"
// the card says only "Sent".
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check_monitor.dart';
import 'package:movera_rider/features/safety/domain/ride_check_questions.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.staging.movera.example',
  );
  final gps = SosPosition(
    lat: 59.3331,
    lng: 18.0651,
    accuracyM: 8,
    at: DateTime.utc(2026, 10, 28, 10),
  );

  late List<http.Request> sent;
  late List<int> statuses;
  late bool detailsStored;

  ApiClient api() => ApiClient(
    env: staging,
    client: MockClient((request) async {
      sent.add(request);
      final status = statuses.isEmpty ? 200 : statuses.removeAt(0);
      final asked = jsonDecode(request.body) as Map<String, dynamic>;
      final body = status == 200
          ? {
              'checkId': asked['checkId'],
              'tripId': 'trp_0001',
              if (asked['answer'] != null) 'answer': asked['answer'],
              'receivedAt': '2026-10-28T10:00:01Z',
              if (asked['answer'] == 'need_help') 'incidentId': 'inc_0007',
              if (detailsStored && asked['details'] != null)
                'detailsStored': true,
            }
          : {
              'code': switch (status) {
                400 => 'invalid_body',
                409 => 'invalid_transition',
                _ => 'unavailable',
              },
              'message': 'x',
              'requestId': 'r',
              'retryable': status >= 500,
            };
      return http.Response(jsonEncode(body), status);
    }),
  );

  RideCheckReporter reporter() =>
      RideCheckReporter(api(), sleep: (_) async {}, locate: () async => gps);

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  setUp(() {
    sent = [];
    statuses = [];
    detailsStored = false;
    SharedPreferences.setMockInitialValues({});
    SafetyStore.resetShared();
    SafetyRepository.resetShared();
    SafetyController.resetShared();
  });

  test('shown report: no answer, the trigger, at and the phone GPS', () async {
    final receipt = await reporter().report(
      tripId: 'trp_0001',
      checkId: 'rc_1',
      trigger: RideCheckTrigger.longStop,
      at: DateTime.utc(2026, 10, 28, 10),
    );
    expect(receipt?.checkId, 'rc_1');
    expect(receipt?.incidentId, isNull);
    expect(sent.single.url.path, '/api/v1/rider/trips/trp_0001/ride-check');
    expect(sent.single.headers['Idempotency-Key'], isNotEmpty);
    expect(body(sent.single), {
      'checkId': 'rc_1',
      'trigger': 'long_stop',
      'at': '2026-10-28T10:00:00.000Z',
      'position': gps.toJson(),
    });
  });

  test('retries with the same Idempotency-Key; 409 is null', () async {
    statuses = [503, 503];
    final receipt = await reporter().report(
      tripId: 'trp_0001',
      checkId: 'rc_2',
      trigger: RideCheckTrigger.offRoute,
      at: DateTime.utc(2026, 10, 28, 10),
      answer: RideCheckWireAnswer.needHelp,
    );
    expect(receipt?.incidentId, 'inc_0007');
    expect(sent, hasLength(3));
    expect(sent.map((r) => r.headers['Idempotency-Key']).toSet(), hasLength(1));
    expect(body(sent.last)['answer'], 'need_help');

    sent.clear();
    statuses = [409];
    expect(
      await reporter().report(
        tripId: 'trp_0001',
        checkId: 'rc_3',
        trigger: RideCheckTrigger.droppedFar,
        at: DateTime.utc(2026, 10, 28, 10),
        answer: RideCheckWireAnswer.ok,
      ),
      isNull,
    );

    statuses = [503, 503, 503, 503];
    await expectLater(
      reporter().report(
        tripId: 'trp_0001',
        checkId: 'rc_4',
        trigger: RideCheckTrigger.droppedFar,
        at: DateTime.utc(2026, 10, 28, 10),
      ),
      throwsA(anything),
    );
  });

  test('without a GPS fix the report goes without position', () async {
    final r = RideCheckReporter(
      api(),
      locate: () async => throw StateError('no gps'),
    );
    await r.report(
      tripId: 'trp_0001',
      checkId: 'rc_5',
      trigger: RideCheckTrigger.possibleCrash,
      at: DateTime.utc(2026, 10, 28, 10),
      answer: RideCheckWireAnswer.ok,
    );
    expect(body(sent.single).containsKey('position'), isFalse);
    expect(body(sent.single)['trigger'], 'possible_crash');
  });

  SafetyStore liveStore() => SafetyStore(
    local: PreferencesSafetyLocalDataSource(memoryOnly: true),
    remote: const UnservedSafetyRemoteDataSource(),
    rideCheckReporter: reporter(),
  );

  test(
    'the store sends ok for answers without alert, need_help with',
    () async {
      final store = liveStore();
      expect(store.reportsRideCheck, isTrue);
      final base = RideCheckSubmission(
        checkId: 'rc_6',
        trigger: RideCheckTrigger.longStop,
        shownAt: DateTime.utc(2026, 10, 28, 10),
        answers: const [],
        context: const RideCheckTripContext(rideId: 'trp_0001'),
      );
      final ok = await store.submitRideCheckAnswers(base);
      expect(ok.alerted, isFalse);
      expect(body(sent.last)['answer'], 'ok');
      final help = await store.submitRideCheckAnswers(
        RideCheckSubmission(
          checkId: 'rc_6',
          trigger: RideCheckTrigger.longStop,
          shownAt: DateTime.utc(2026, 10, 28, 10),
          answers: const [],
          context: const RideCheckTripContext(rideId: 'trp_0001'),
          alert: true,
        ),
      );
      expect(help.alerted, isTrue);
      expect(help.alertId, 'inc_0007');
      expect(body(sent.last)['answer'], 'need_help');
    },
  );

  // W1-1: what the rider answers on the card goes with the report as
  // `details { reasonCode, answers, note }`.
  group('the answers reach Movera', () {
    late SafetyStore store;
    late RideCheckController rideCheck;

    Future<void> open(RideCheckTrigger trigger) async {
      store = liveStore();
      final safety = SafetyController(
        session: store,
        emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
        audio: SafetyAudioService(store: store),
      );
      await safety.load();
      rideCheck = RideCheckController.forSafety(safety);
      addTearDown(rideCheck.dispose);
      await rideCheck.open(trigger, rideId: 'trp_0001');
      await rideCheck.settle();
    }

    Map<String, dynamic> savedPayload() => store.rideCheckEvents.single.payload;

    test('asked to leave the car: ok with the reason', () async {
      await open(RideCheckTrigger.droppedFar);
      rideCheck
        ..chooseRow(RideCheckRowId.askedToLeave)
        ..done();
      await rideCheck.settle();
      expect(sent, hasLength(2));
      expect(body(sent.first).containsKey('details'), isFalse);
      expect(body(sent.last)['answer'], 'ok');
      expect(body(sent.last)['details'], {'reasonCode': 'asked_to_leave'});
    });

    test(
      'a red row: the alert has the reason, the close all answers',
      () async {
        await open(RideCheckTrigger.longStop);
        rideCheck.chooseRow(RideCheckRowId.accident);
        await rideCheck.settle();
        expect(body(sent.last)['answer'], 'need_help');
        expect(body(sent.last)['details'], {'reasonCode': 'accident'});
        rideCheck
          ..choose('anyone_hurt', RideCheckOptionId.no)
          ..choose('car_safe_place', RideCheckOptionId.yes)
          ..choose('other_person_ok', RideCheckOptionId.notSure)
          ..done();
        await rideCheck.settle();
        expect(body(sent.last)['answer'], 'need_help');
        expect(body(sent.last)['details'], {
          'reasonCode': 'accident',
          'answers': [
            {'questionId': 'anyone_hurt', 'optionId': 'no'},
            {'questionId': 'car_safe_place', 'optionId': 'yes'},
            {'questionId': 'other_person_ok', 'optionId': 'not_sure'},
          ],
        });
      },
    );

    test('own words are trimmed and go with the reason', () async {
      await open(RideCheckTrigger.offRoute);
      rideCheck
        ..chooseRow(RideCheckRowId.somethingElse)
        ..setNote('  The road was closed ')
        ..done();
      await rideCheck.settle();
      expect(body(sent.last)['answer'], 'ok');
      expect(body(sent.last)['details'], {
        'reasonCode': 'something_else',
        'note': 'The road was closed',
      });
    });

    test('a plain "I am OK" and Call 112 alone send no details', () async {
      await open(RideCheckTrigger.longStop);
      await rideCheck.call112();
      await rideCheck.settle();
      expect(body(sent.last)['answer'], 'need_help');
      rideCheck.imOk();
      await rideCheck.settle();
      expect(sent.map(body).where((b) => b.containsKey('details')), isEmpty);
    });

    test(
      'refused with 400: the same report again at once without details',
      () async {
        await open(RideCheckTrigger.longStop);
        sent.clear();
        statuses = [400];
        rideCheck.chooseRow(RideCheckRowId.unsafe);
        await rideCheck.settle();
        expect(sent, hasLength(2));
        final first = body(sent.first);
        expect(first.remove('details'), {'reasonCode': 'feel_unsafe'});
        expect(body(sent.last), first);
        expect(body(sent.last)['answer'], 'need_help');
        // Another body needs another key; the first was never taken.
        expect(
          sent.last.headers['Idempotency-Key'],
          isNot(sent.first.headers['Idempotency-Key']),
        );
        expect(rideCheck.session?.alertState, RideCheckAlertState.sent);
      },
    );

    test('after a refusal the report still has all its retries', () async {
      statuses = [503, 503, 503, 400, 503, 503, 503];
      final receipt =
          await RideCheckReporter(
            api(),
            sleep: (_) async {},
            locate: () async => gps,
          ).report(
            tripId: 'trp_0001',
            checkId: 'rc_8',
            trigger: RideCheckTrigger.longStop,
            at: DateTime.utc(2026, 12, 25, 10),
            answer: RideCheckWireAnswer.needHelp,
            details: {'reasonCode': 'accident'},
          );
      expect(receipt?.incidentId, 'inc_0007');
      expect(sent, hasLength(8));
    });

    test('a 400 without details is still an error', () async {
      statuses = [400];
      await expectLater(
        reporter().report(
          tripId: 'trp_0001',
          checkId: 'rc_9',
          trigger: RideCheckTrigger.longStop,
          at: DateTime.utc(2026, 12, 25, 10),
        ),
        throwsA(anything),
      );
      expect(sent, hasLength(1));
    });

    test('detailsStored is kept on the saved check, only when said', () async {
      await open(RideCheckTrigger.droppedFar);
      rideCheck
        ..chooseRow(RideCheckRowId.wrongPlace)
        ..done();
      await rideCheck.settle();
      expect(savedPayload().containsKey('detailsStored'), isFalse);

      SafetyStore.resetShared();
      detailsStored = true;
      await open(RideCheckTrigger.longStop);
      rideCheck.chooseRow(RideCheckRowId.accident);
      await rideCheck.settle();
      expect(savedPayload()['detailsStored'], isTrue);
      // The close did not arrive: its answers are not stored.
      statuses = [503, 503, 503, 503];
      rideCheck
        ..choose('anyone_hurt', RideCheckOptionId.no)
        ..done();
      await rideCheck.settle();
      expect(savedPayload().containsKey('detailsStored'), isFalse);
      expect(savedPayload()['answers'], hasLength(2));
    });

    test('at most 6 answers and 280 characters, never half a character', () {
      final at = DateTime.utc(2026, 12, 25, 10);
      Map<String, dynamic>? details(List<RideCheckAnswer> answers) =>
          RideCheckSubmission(
            checkId: 'rc_10',
            trigger: RideCheckTrigger.longStop,
            shownAt: at,
            answers: answers,
            context: const RideCheckTripContext(rideId: 'trp_0001'),
          ).details;
      RideCheckAnswer row(RideCheckRowId id) =>
          RideCheckAnswer.row(rideCheckRow(id), at);
      final long = details([
        row(RideCheckRowId.somethingElse),
        for (var i = 0; i < 8; i++)
          RideCheckAnswer(
            kind: RideCheckAnswerKind.question,
            id: 'q$i',
            label: 'Yes',
            value: 'yes',
            at: at,
          ),
        RideCheckAnswer.note('${'a' * 279}\u{1F697} more', at),
      ])!;
      expect(long['answers'], hasLength(6));
      expect(long['note'], 'a' * 279);
      expect(
        details([
          row(RideCheckRowId.somethingElse),
          RideCheckAnswer.note('  ', at),
        ]),
        {'reasonCode': 'something_else'},
      );
      // A card brought back after a restart: the red row stays the reason.
      expect(
        details([
          row(RideCheckRowId.accident),
          row(RideCheckRowId.carBrokeDown),
        ])!['reasonCode'],
        'accident',
      );
    });
  });

  test('the demo (mock) store reports nothing to movera-server', () async {
    final store = SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
      remote: const UnservedSafetyRemoteDataSource(),
    );
    expect(store.reportsRideCheck, isFalse);
    await store.reportRideCheckShown(
      tripId: 'trp_0001',
      checkId: 'rc_7',
      trigger: RideCheckTrigger.longStop,
      at: DateTime.utc(2026, 10, 28, 10),
    );
    expect(sent, isEmpty);
  });

  testWidgets('I need help: shown + need_help reports, the card says only '
      '"Sent"', (tester) async {
    final shot = Platform.environment['MOVERA_SHOT'];
    if (shot != null) await tester.runAsync(_loadFonts);
    L10n.use(shot != null ? 'sv' : 'en');
    addTearDown(() => L10n.use('en'));
    final store = liveStore();
    final safety = SafetyController(
      session: store,
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      audio: SafetyAudioService(store: store),
    );
    await tester.runAsync(safety.load);
    final rideCheck = RideCheckController.forSafety(safety);
    addTearDown(rideCheck.dispose);
    rideCheck.attachTrip(
      const RideCheckTripContext(rideId: 'trp_0001'),
      const RideCheckPlan(
        pickup: GeoPoint(59.3429, 18.0496),
        destination: GeoPoint(59.36, 18.0),
      ),
    );
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            body: Stack(
              children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF8FA3B0), Color(0xFFDDE3E6)],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: RideCheckLayer(
                    rideId: 'trp_0001',
                    controller: rideCheck,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => rideCheck.open(RideCheckTrigger.longStop, rideId: 'trp_0001'),
    );
    await tester.runAsync(rideCheck.settle);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    final row = find.byKey(const ValueKey<String>('ride-check-row-accident'));
    final redRow = row.evaluate().isNotEmpty
        ? row
        : find
              .byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'ride-check-row-',
                    ),
              )
              .first;
    await tester.ensureVisible(redRow);
    await tester.tap(redRow);
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }

    final bodies = [for (final r in sent) body(r)];
    expect(bodies.first.containsKey('answer'), isFalse);
    expect(bodies.first['trigger'], 'long_stop');
    expect(bodies.any((b) => b['answer'] == 'need_help'), isTrue);
    expect(bodies.map((b) => b['checkId']).toSet(), hasLength(1));
    final banner = find.byKey(
      const ValueKey<String>('ride-check-alert-banner'),
    );
    expect(banner, findsOneWidget);
    expect(
      find.descendant(of: banner, matching: find.text(L10n.current.rcSent)),
      findsOneWidget,
    );
    expect(find.text(L10n.current.rcAlertSentBody), findsNothing);

    if (shot != null) {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(shot)
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
  });
}

/// Screenshots only: real glyphs for the Poppins families the card asks for.
Future<void> _loadFonts() async {
  const dir = '/usr/share/fonts/truetype/dejavu';
  Future<ByteData> bytes(String f) async =>
      ByteData.sublistView(File('$dir/$f').readAsBytesSync());
  for (final (family, file) in [
    ('Poppins_regular', 'DejaVuSans.ttf'),
    ('Poppins_500', 'DejaVuSans.ttf'),
    ('Poppins_600', 'DejaVuSans-Bold.ttf'),
    ('Poppins_700', 'DejaVuSans-Bold.ttf'),
    ('Roboto', 'DejaVuSans.ttf'),
  ]) {
    await (FontLoader(family)..addFont(bytes(file))).load();
  }
}
