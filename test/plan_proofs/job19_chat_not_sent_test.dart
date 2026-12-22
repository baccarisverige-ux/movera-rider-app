import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transport implements TripMessagesTransport {
  final List<Completer<ChatMessage>> sends = [];
  final List<String> keys = [];

  @override
  Future<ChatMessage> send(
    String tripId,
    String text, {
    required String idempotencyKey,
  }) {
    keys.add(idempotencyKey);
    sends.add(Completer<ChatMessage>());
    return sends.last.future;
  }

  @override
  Future<List<ChatMessage>> list(String tripId) async => const [];
}

/// Plan job 19, N5: the rider sends, closes the chat, and the send fails:
/// on reopening the message says "not sent" and can be sent again.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(MessagesRepository.clearAllSessions);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  Future<MessagesController> openChat(
    WidgetTester tester,
    _Transport transport,
  ) async {
    final controller = MessagesController.forRide(
      'trp_1',
      transport: transport,
    );
    await pump(
      tester,
      Chat(rideId: 'trp_1', driverName: 'Driver', controller: controller),
    );
    return controller;
  }

  /// Closes the chat; the screen disposes a controller it owns.
  Future<void> closeChat(WidgetTester tester, MessagesController c) async {
    await pump(tester, const Text('MAP'));
    c.dispose();
  }

  testWidgets('failed after closing: not sent, and the retry goes out', (
    tester,
  ) async {
    final transport = _Transport();
    final first = await openChat(tester, transport);
    expect(first.send('I am outside'), isTrue);
    await tester.pump();
    await closeChat(tester, first);
    transport.sends.single.completeError(StateError('no network'));
    await tester.pumpAndSettle();

    final again = await openChat(tester, transport);
    addTearDown(again.dispose);
    expect(again.messages.single.delivery, ChatDelivery.failed);
    expect(find.text(L10n.current.chatNotSentRetry), findsOneWidget);
    await tester.tap(find.text('I am outside'));
    await tester.pump();
    expect(transport.keys, hasLength(2));
    expect(transport.keys.toSet(), hasLength(1));
    transport.sends.last.completeError(StateError('end of test'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  test('sent after closing: the message is sent, not sending', () async {
    final transport = _Transport();
    final first = MessagesController.forRide('trp_1', transport: transport)
      ..send('I am outside')
      ..dispose();
    transport.sends.single.complete(_sent('I am outside'));
    await Future<void>.delayed(Duration.zero);
    expect(first.messages.single.delivery, ChatDelivery.sent);
    expect(first.messages.single.messageId, 'm1');
  });

  test('the ride ended meanwhile: the late answer stores nothing', () async {
    final transport = _Transport();
    final chat = MessagesController.forRide('trp_1', transport: transport)
      ..send('I am outside')
      ..dispose();
    MessagesController.closeRide('trp_1');
    transport.sends.single.complete(_sent('I am outside'));
    await Future<void>.delayed(Duration.zero);
    expect(chat.messages, isEmpty);
  });
}

ChatMessage _sent(String text) => ChatMessage(
  text: text,
  sender: ChatMessageSender.rider,
  messageId: 'm1',
  sentAt: DateTime.utc(2026, 12, 22, 10),
);
