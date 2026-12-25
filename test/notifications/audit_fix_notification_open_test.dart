import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/history/presentation/ride_receipt_page.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePushService implements PushService {
  final StreamController<PushPayload> opened =
      StreamController<PushPayload>.broadcast();

  @override
  Stream<PushPayload> get foregroundMessages => const Stream.empty();

  @override
  Stream<PushPayload> get openedMessages => opened.stream;

  @override
  Future<PushPayload?> takeInitialMessage() async => null;

  @override
  Future<void> register() async {}

  @override
  Future<void> unregister() async {}
}

/// NAV-2 / NAV-8 / NAV-10: notification and Safety openers.
Future<void> _pumpApp(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) =>
          MaterialApp(navigatorKey: moveraNavigatorKey, home: home),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideRestoreCoordinator.instance.authRootShowing = false;
  });
  tearDown(() => RideRestoreCoordinator.instance.authRootShowing = false);

  testWidgets('nothing opens over Sign in', (tester) async {
    await _pumpApp(tester, const Text('SIGN-IN-ROOT'));
    RideRestoreCoordinator.instance.authRootShowing = true;

    expect(pushPageOnce(() => const Text('SAFETY'), AppRoutes.safety), isFalse);
    expect(await openRideFromNotification('ride_x'), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('SAFETY'), findsNothing);
    expect(moveraNavigatorKey.currentState!.canPop(), isFalse);
  });

  testWidgets('a repeated open does not stack a second copy', (tester) async {
    await _pumpApp(tester, const Text('HOME-ROOT'));
    expect(pushPageOnce(() => const Text('SAFETY'), AppRoutes.safety), isTrue);
    await tester.pumpAndSettle();
    expect(pushPageOnce(() => const Text('SAFETY'), AppRoutes.safety), isTrue);
    await tester.pumpAndSettle();

    moveraNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('SAFETY'), findsNothing);
    expect(find.text('HOME-ROOT'), findsOneWidget);
  });

  testWidgets('a row of an ended ride says so, and a double tap opens once', (
    tester,
  ) async {
    final store = NotificationsRepository();
    final controller = NotificationsController(store: store);
    controller.ingest(
      const PushPayload(
        type: 'card_confirm_needed',
        title: 'Confirm your card',
        body: 'For your booked ride.',
        messageId: 'nav10',
        rideId: 'ride-ended',
      ),
      read: false,
    );
    var calls = 0;
    final gate = Completer<bool>();
    await _pumpApp(
      tester,
      NotificationScreen(
        controller: controller,
        openRide: (_) {
          calls += 1;
          return gate.future;
        },
        openHistory: (_) {},
      ),
    );

    await tester.tap(find.text('Confirm your card'));
    await tester.pump();
    await tester.tap(find.text('Confirm your card'));
    await tester.pump();
    expect(calls, 1);

    gate.complete(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('This ride has ended.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a ride with no live snapshot reports nothing to open', (
    tester,
  ) async {
    await _pumpApp(tester, const Text('HOME-ROOT'));
    final opened = await tester.runAsync(
      () => openRideFromNotification('ride_gone'),
    );
    expect(opened, isFalse);
  });

  // Owner's order 2026-12-25: a tap on a phone notice of an ended ride does
  // the same as its row inside the app.
  testWidgets('a phone notice of an ended ride says so and opens Rides, once', (
    tester,
  ) async {
    await _pumpApp(tester, const Scaffold(body: Text('HOME-ROOT')));
    Future<bool> tap(bool running) => openRideFromPush(
      'ride-ended',
      open: (_) async => running,
      rides: () => const Scaffold(body: Text('RIDES')),
    );
    expect(await tap(true), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsNothing);

    expect(await tap(false), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsOneWidget);
    expect(find.text('This ride has ended.'), findsOneWidget);
    expect(await tap(false), isTrue);
    await tester.pumpAndSettle();
    moveraNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsNothing);
    expect(find.text('HOME-ROOT'), findsOneWidget);

    RideRestoreCoordinator.instance.authRootShowing = true;
    expect(await tap(false), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsNothing);
  });

  testWidgets('a phone notice of a receipt opens that receipt', (tester) async {
    await _pumpApp(tester, const Scaffold(body: Text('HOME-ROOT')));
    expect(await openReceiptFromPush('trp_12'), isTrue);
    expect(await openReceiptFromPush('trp_12'), isTrue);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final page = find.byType(RideReceiptPage, skipOffstage: false);
    expect(tester.widget<RideReceiptPage>(page).tripId, 'trp_12');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });

  test('the coordinator sends a receipt notice to the receipt, a ride notice '
      'to the ride', () async {
    final push = _FakePushService();
    final opened = <String>[];
    final coordinator = PushCoordinator(
      push: push,
      notifications: NotificationsController(store: NotificationsRepository()),
      openRide: (id) async {
        opened.add('ride $id');
        return true;
      },
      openReceipt: (id) async {
        opened.add('receipt $id');
        return true;
      },
      openNotifications: () => opened.add('list'),
    );
    await coordinator.start();
    push.opened.add(
      const PushPayload(
        type: 'receipt',
        messageId: 'r1',
        deepLink: 'movera-rider://trips/trp_12/receipt',
      ),
    );
    push.opened.add(
      const PushPayload(type: 'trip_update', messageId: 'r2', rideId: 'trp_13'),
    );
    await pumpEventQueue();
    expect(opened, ['receipt trp_12', 'ride trp_13']);
    await coordinator.stop();
  });
}
