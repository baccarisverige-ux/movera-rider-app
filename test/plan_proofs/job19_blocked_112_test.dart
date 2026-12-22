import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/account_status/application/blocked_ride_watch.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Push extends NoopPushService {
  final front = StreamController<PushPayload>.broadcast(sync: true);
  final tapped = StreamController<PushPayload>.broadcast(sync: true);

  @override
  Stream<PushPayload> get foregroundMessages => front.stream;

  @override
  Stream<PushPayload> get openedMessages => tapped.stream;
}

/// Plan job 19, safety: the paused / blocked screen always has the 112
/// button, and a Ride check that waits for an answer stands on top of it.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  late List<String> opened;
  late SafetyController safety;
  late RideCheckController checks;

  final call112 = find.byKey(const Key('content-sos'));
  final support = find.byKey(const ValueKey('account-status-support'));
  final card = find.byType(RideCheckCard);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetSafetyMockForProcess();
    AppScope.instance;
    opened = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      if (call.method == 'launch') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    final store = SafetyStore(
      local: PreferencesSafetyLocalDataSource(memoryOnly: true),
      remote: ApiSafetyRemoteDataSource(
        ApiClient(client: InProcessMockClient()),
      ),
    );
    safety = SafetyController(
      session: store,
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      audio: SafetyAudioService(store: store),
    );
    checks = RideCheckController.forSafety(safety);
    RideCheckController.sharedForTest = checks;
    BlockedRideWatch.debugRead = () async => null;
    addTearDown(() {
      messenger.setMockMethodCallHandler(launcher, null);
      RideCheckController.sharedForTest = null;
      BlockedRideWatch.debugRead = null;
      RiderModeration.current.value = RiderModeration.none;
    });
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => ModerationGate(child: child!),
          home: const Scaffold(body: Text('HOME')),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> ask() => checks.openServer(
    rideId: 'trp_ended',
    checkId: 'chk_1',
    trigger: RideCheckTrigger.droppedFar,
  );

  for (final level in [ModerationLevel.paused, ModerationLevel.banned]) {
    testWidgets('${level.name}: 112 is one tap away', (tester) async {
      RiderModeration.current.value = RiderModeration(level: level);
      await pump(tester);
      // The same place as on "Update the app".
      expect(tester.getTopRight(call112), const Offset(776, 12));
      await tester.tap(call112);
      await tester.pump();
      expect(opened, ['tel:112']);
    });
  }

  testWidgets('small phone, long reason: 112 can be tapped', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    RiderModeration.current.value = RiderModeration(
      level: ModerationLevel.paused,
      reason: 'Repeated cancellations after the driver had arrived',
      until: DateTime.utc(2026, 12, 30, 10),
    );
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(call112.hitTestable(), findsOneWidget);
  });

  testWidgets('a waiting Ride check stands on top and can be answered', (
    tester,
  ) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
    expect(card, findsNothing);
    await ask();
    await settle(tester);
    expect(card.hitTestable(), findsOneWidget);
    expect(support.hitTestable(), findsNothing);

    checks.imOk();
    await settle(tester);
    expect(card, findsNothing);
    expect(support.hitTestable(), findsOneWidget);
  });

  testWidgets('the Ride check was there before the block', (tester) async {
    await pump(tester);
    await ask();
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await settle(tester);
    expect(card.hitTestable(), findsOneWidget);
  });

  testWidgets('it comes in front of the support pages', (tester) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
    await tester.tap(support);
    await settle(tester);
    await ask();
    await settle(tester);
    expect(card.hitTestable(), findsOneWidget);
  });

  testWidgets('after 30 minutes the server takes no answer: it goes', (
    tester,
  ) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
    await ask();
    await settle(tester);
    await tester.pump(const Duration(minutes: 29));
    expect(card, findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    await settle(tester);
    expect(card, findsNothing);
    expect(support.hitTestable(), findsOneWidget);
  });

  testWidgets('a rider who is answering keeps the card', (tester) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
    await ask();
    await settle(tester);
    checks.chooseRow(checks.session!.rows.first.id);
    await tester.pump(const Duration(minutes: 31));
    await settle(tester);
    expect(card.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the app was closed: the card of this ride comes back', (
    tester,
  ) async {
    await ask();
    await checks.settle();
    // A new start of the app: only what is kept on the phone.
    checks = RideCheckController.forSafety(safety);
    RideCheckController.sharedForTest = checks;
    expect(checks.session, isNull);
    AppScope.instance.ride.rideId = 'trp_ended';
    addTearDown(() => AppScope.instance.ride.rideId = null);
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
    expect(card.hitTestable(), findsOneWidget);
  });

  Future<void> blocked(WidgetTester tester) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await pump(tester);
  }

  void ended(Duration ago) {
    final at = DateTime.now().subtract(ago);
    LastCompletedRide.remember(
      RideSnapshot(
        rideId: 'trp_ended',
        status: RideStatus.tripCompleted,
        pickupAddress: 'A',
        destinationAddress: 'B',
        pickupLat: 59.3,
        pickupLng: 18,
        destinationLat: 59.4,
        destinationLng: 18,
        rideType: 'Movera',
        price: 100,
        paymentMethod: 'Cash',
        savedAt: at,
        completedAt: at,
      ),
    );
    addTearDown(LastCompletedRide.clear);
  }

  testWidgets('the 30 minutes count from the end of the ride', (tester) async {
    ended(const Duration(minutes: 25));
    await blocked(tester);
    await ask();
    await settle(tester);
    expect(card, findsOneWidget);
    await tester.pump(const Duration(minutes: 3));
    expect(card, findsOneWidget);
    await tester.pump(const Duration(minutes: 3));
    await settle(tester);
    expect(card, findsNothing);
  });

  testWidgets('a ride that ended more than 30 minutes ago asks nothing', (
    tester,
  ) async {
    ended(const Duration(minutes: 40));
    await blocked(tester);
    await ask();
    await settle(tester);
    expect(card, findsNothing);
    expect(support.hitTestable(), findsOneWidget);
  });

  for (final (code, detail) in [
    (409, 'invalid_transition'),
    (403, 'account_suspended'),
  ]) {
    testWidgets('help refused ($code): not sent, and 112 to tap', (
      tester,
    ) async {
      var calls = 0;
      final dialer = RecordingEmergencyDialer();
      final store = SafetyStore(
        local: PreferencesSafetyLocalDataSource(memoryOnly: true),
        remote: ApiSafetyRemoteDataSource(
          ApiClient(client: InProcessMockClient()),
        ),
        rideCheckReporter: RideCheckReporter(
          ApiClient(
            client: MockClient((_) async {
              calls++;
              return http.Response(
                '{"error":{"code":"$detail","message":"no"}}',
                code,
              );
            }),
          ),
          sleep: (_) async {},
          locate: () async => null,
        ),
      );
      checks = RideCheckController.forSafety(
        SafetyController(
          session: store,
          emergency: EmergencyCallService(dialer: dialer),
          audio: SafetyAudioService(store: store),
        ),
      );
      RideCheckController.sharedForTest = checks;
      await blocked(tester);
      await ask();
      await settle(tester);
      // "I was left..." rows are not calls for help; the red ones are.
      checks.chooseRow(checks.session!.rows.firstWhere((r) => r.red).id);
      await settle(tester);
      expect(calls, 1);
      expect(find.text(L10n.current.rcAlertFailedTitle), findsOneWidget);
      expect(find.text(L10n.current.rcSent), findsNothing);
      expect(find.text(L10n.current.rcAlertSentTitle), findsNothing);
      final now = find.byKey(const ValueKey('ride-check-call-112-now'));
      await tester.ensureVisible(now);
      await tester.tap(now);
      await settle(tester);
      expect(dialer.calls, ['112']);
    });
  }

  group('a Ride check push on the blocked screen', () {
    late _Push push;

    PushPayload payload({
      String trip = 'trp_ended',
      String check = 'srv_9',
      Duration answerIn = const Duration(minutes: 2),
    }) => PushPayload.fromMap({
      'kind': 'ride_check',
      'deepLink': 'movera-rider://trips/$trip',
      'tripId': trip,
      'checkId': check,
      'trigger': 'dropped_far',
      'answerBy': DateTime.now().toUtc().add(answerIn).toIso8601String(),
      'sound': 'default',
      'vibrate': 'true',
    });

    Future<void> start() async {
      push = _Push();
      final coordinator = PushCoordinator(
        push: push,
        openRide: (_) async => true,
        openNotifications: () {},
      );
      await coordinator.start();
      addTearDown(coordinator.stop);
      AppScope.instance.ride.rideId = 'trp_ended';
      addTearDown(() => AppScope.instance.ride.rideId = null);
    }

    testWidgets('app open: the card opens; twice is one card', (tester) async {
      await start();
      await blocked(tester);
      push.front.add(payload());
      await settle(tester);
      expect(card.hitTestable(), findsOneWidget);
      expect(checks.session!.checkId, 'srv_9');
      push.front.add(payload());
      await settle(tester);
      expect(card, findsOneWidget);
      checks.imOk();
      await settle(tester);
      expect(card, findsNothing);
      push.tapped.add(payload());
      await settle(tester);
      expect(card, findsNothing);
    });

    testWidgets('tapped: the card opens', (tester) async {
      await start();
      await blocked(tester);
      push.tapped.add(payload());
      await settle(tester);
      expect(card.hitTestable(), findsOneWidget);
    });

    testWidgets('it came just before the blocked screen', (tester) async {
      await start();
      push.front.add(payload());
      await blocked(tester);
      expect(card.hitTestable(), findsOneWidget);
    });

    testWidgets('answered, then a new start: the old push opens nothing', (
      tester,
    ) async {
      await start();
      await blocked(tester);
      push.front.add(payload());
      await settle(tester);
      checks.imOk();
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
      checks = RideCheckController.forSafety(safety);
      RideCheckController.sharedForTest = checks;
      await blocked(tester);
      push.tapped.add(payload());
      await settle(tester);
      expect(card, findsNothing);
    });

    testWidgets('another ride, an old one or a broken one opens nothing', (
      tester,
    ) async {
      await start();
      await blocked(tester);
      for (final bad in [
        payload(trip: 'trp_somebody_else'),
        payload(answerIn: const Duration(minutes: -31)),
        PushPayload.fromMap({'kind': 'ride_check', 'tripId': 'trp_ended'}),
        PushPayload.fromMap({
          'kind': 'ride_check',
          'tripId': 'trp_ended',
          'checkId': 'srv_9',
          'trigger': 'open_the_door',
        }),
      ]) {
        push.front.add(bad);
        push.tapped.add(bad);
        await settle(tester);
        expect(card, findsNothing);
      }
      expect(tester.takeException(), isNull);
      expect(support.hitTestable(), findsOneWidget);
    });
  });
}
