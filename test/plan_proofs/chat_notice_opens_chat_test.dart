import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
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

class _Feed implements RideRealtime {
  @override
  bool get supportsRiderSignals => false;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => const Stream.empty();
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
  void dispose() {}
}

const _ride = 'trp_chat';

/// L-CHAT-PUSH, the rider side: a notice "New message from {name}" opens the
/// ride with its chat, and never becomes a line in the app's own list.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // A deferred load does not finish inside a widget test's fake clock.
    await loadDeferredScreens();
  });

  late _Push push;
  late NotificationsRepository list;
  late int listOpened;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    MessagesRepository.clearAllSessions();
    L10n.use('en');
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
    final live = AppScope.instance.rideRealtime;
    AppScope.instance.rideRealtime = _Feed();
    addTearDown(() => AppScope.instance.rideRealtime = live);
    push = _Push();
    list = NotificationsRepository();
    listOpened = 0;
  });

  PushPayload notice({String kind = 'trip_message', String ride = _ride}) =>
      PushPayload.fromMap({
        'notificationId': 'ntf_1',
        'kind': kind,
        'deepLink': 'movera://trips/$ride',
        'title': 'New message from Anna',
        'body': 'Open Movera to read it.',
      });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final coordinator = PushCoordinator(
      push: push,
      openRide: openRideFromNotification,
      openChat: openChatFromNotification,
      openNotifications: () => listOpened++,
      notifications: NotificationsController(store: list),
    );
    await coordinator.start();
    addTearDown(coordinator.stop);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('HOME')),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> keepRide({RideStatus status = RideStatus.driverArriving}) =>
      RideSnapshotStore.save(
        RideSnapshot(
          rideId: _ride,
          status: status,
          savedAt: DateTime.now(),
          pickupAddress: 'Vasagatan 1',
          destinationAddress: 'Kungsgatan 2',
          pickupLat: 59.3293,
          pickupLng: 18.0686,
          destinationLat: 59.3326,
          destinationLng: 18.0649,
          rideType: 'Movera',
          price: 86,
          paymentMethod: 'Cash',
          driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
        ),
      );

  /// The ride kept on this phone, with its screen up.
  Future<void> rideOnScreen(WidgetTester tester) async {
    await keepRide();
    unawaited(
      moveraNavigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.waitingForDriver),
          builder: (_) => WaitingForDriver(
            pickupAddress: 'Vasagatan 1',
            destinationAddress: 'Kungsgatan 2',
            pickupPosition: const LatLng(59.3293, 18.0686),
            destinationPosition: const LatLng(59.3326, 18.0649),
            rideType: 'Movera',
            price: 86,
            currency: 'SEK',
            paymentMethod: 'Cash',
            rideId: _ride,
            driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
            realtime: _Feed(),
            persistRideSnapshot: false,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, PushPayload payload) async {
    push.tapped.add(payload);
    await settle(tester);
  }

  final chat = find.byType(Chat);

  testWidgets('a tapped chat notice opens the chat of that ride', (
    tester,
  ) async {
    await start(tester);
    await rideOnScreen(tester);
    expect(chat, findsNothing);
    await tap(tester, notice());
    expect(chat, findsOneWidget);
    expect(tester.widget<Chat>(chat).rideId, _ride);
    expect(tester.widget<Chat>(chat).driverName, 'Anna');
    expect(list.all(), isEmpty);
    expect(listOpened, 0);
    // Back goes to the ride, and the chat does not open again by itself.
    moveraNavigatorKey.currentState!.pop();
    await settle(tester);
    expect(chat, findsNothing);
    expect(find.byType(WaitingForDriver), findsOneWidget);
  });

  testWidgets('the ride is not on screen yet: the ride, then its chat', (
    tester,
  ) async {
    await start(tester);
    await keepRide();
    final restore = RideRestoreCoordinator.instance;
    final before = restore.onReplaceRoot;
    addTearDown(() {
      restore.onReplaceRoot = before;
      restore.showing = RestoredSurface.home;
    });
    restore.onReplaceRoot = (page) => unawaited(
      moveraNavigatorKey.currentState!.pushReplacement<void, void>(
        MaterialPageRoute<void>(builder: (_) => page),
      ),
    );
    await tap(tester, notice());
    expect(chat, findsOneWidget);
    expect(tester.widget<Chat>(chat).rideId, _ride);
    moveraNavigatorKey.currentState!.pop();
    await settle(tester);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('the driver is gone and the app searches: no chat, also not '
      'later', (tester) async {
    await start(tester);
    await keepRide(status: RideStatus.findingDriver);
    RideRestoreCoordinator.instance.showing = RestoredSurface.finding;
    addTearDown(
      () => RideRestoreCoordinator.instance.showing = RestoredSurface.home,
    );
    await tap(tester, notice());
    await rideOnScreen(tester);
    expect(find.byType(WaitingForDriver), findsOneWidget);
    expect(chat, findsNothing);
  });

  testWidgets('the chat is open already: what the rider was writing stays', (
    tester,
  ) async {
    await start(tester);
    await rideOnScreen(tester);
    await tap(tester, notice());
    await tester.enterText(
      find.descendant(of: chat, matching: find.byType(EditableText)),
      'I am at the',
    );
    await tap(tester, notice());
    expect(chat, findsOneWidget);
    expect(find.text('I am at the'), findsOneWidget);
  });

  testWidgets('another notice of the ride opens the ride, not the chat', (
    tester,
  ) async {
    await start(tester);
    await rideOnScreen(tester);
    await tap(tester, notice(kind: 'trip_update'));
    expect(chat, findsNothing);
    expect(find.byType(WaitingForDriver), findsOneWidget);
  });

  testWidgets('the app is in front: no list line, nothing opens', (
    tester,
  ) async {
    await start(tester);
    await rideOnScreen(tester);
    push.front.add(notice());
    await settle(tester);
    expect(list.all(), isEmpty);
    expect(chat, findsNothing);
    expect(find.text('New message from Anna'), findsNothing);
  });

  testWidgets('the ride is over: no chat and no list', (tester) async {
    await start(tester);
    await tap(tester, notice(ride: 'trp_over'));
    expect(chat, findsNothing);
    expect(find.text('HOME'), findsOneWidget);
    expect(list.all(), isEmpty);
    expect(listOpened, 0);
  });

  testWidgets('a waiting Ride check stays in front of the chat', (
    tester,
  ) async {
    await start(tester);
    await rideOnScreen(tester);
    await RideCheckController.shared.openServer(
      rideId: _ride,
      checkId: 'chk_1',
      trigger: RideCheckTrigger.longStop,
    );
    await settle(tester);
    expect(RideCheckController.shared.blocks(_ride), isTrue);
    await tap(tester, notice());
    expect(chat, findsNothing);
    RideCheckController.shared.imOk();
    await settle(tester);
    expect(chat, findsNothing);
  });
}
