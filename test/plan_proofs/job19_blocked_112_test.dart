import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/api/safety_mock_api.dart';
import 'package:movera_rider/features/account_status/application/blocked_ride_watch.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
