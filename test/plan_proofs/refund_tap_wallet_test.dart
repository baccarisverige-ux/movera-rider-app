import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Push implements PushService {
  final opened = StreamController<PushPayload>.broadcast();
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

/// L-REFUND-TAP-FALLBACK: a refund notice whose refund no longer waits (the
/// rider chose already, or it went back to the card) opens the Wallet, where
/// the money is, not the Notifications list.
void main() {
  // The page reads the rides kept on the phone too, for their receipts.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const refund = PushPayload(
    type: PushPayload.refundKind,
    title: 'Money back',
    body: 'You got 99 kr back.',
    messageId: 'm1',
    deepLink: 'movera://trip/trp_1',
  );

  for (final (name, waits, fails) in [
    ('a refund waits', true, false),
    ('nothing waits', false, false),
    ('the refunds cannot be read', false, true),
  ]) {
    final expected = waits ? ['refund'] : ['refund', 'wallet'];

    Future<bool> openRefund(List<String> opened) async {
      opened.add('refund');
      if (fails) throw StateError('no answer');
      return waits;
    }

    test('a push, $name', () async {
      final push = _Push();
      final opened = <String>[];
      final coordinator = PushCoordinator(
        push: push,
        notifications: NotificationsController(
          store: NotificationsRepository(),
        ),
        openRide: (_) async {
          opened.add('ride');
          return true;
        },
        openNotifications: () async => opened.add('list'),
        openRefund: (_) => openRefund(opened),
        openWallet: () async {
          opened.add('wallet');
          return true;
        },
      );
      await coordinator.start();
      push.opened.add(refund);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(opened, expected);
    });

    testWidgets('a row in Notifications, $name', (tester) async {
      final controller = NotificationsController(
        store: NotificationsRepository(),
      )..ingest(refund, read: false);
      final opened = <String>[];
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            home: NotificationScreen(
              controller: controller,
              openRide: (_) async {
                opened.add('ride');
                return true;
              },
              openHistory: (_) => opened.add('history'),
              openRefund: (_) => openRefund(opened),
              openWallet: () async {
                opened.add('wallet');
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Money back'));
      await tester.pumpAndSettle();
      expect(opened, expected);
    });
  }
}
