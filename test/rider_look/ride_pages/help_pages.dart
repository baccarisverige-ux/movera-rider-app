import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/messages/domain/chat_options.dart';
import 'package:movera_rider/features/messages/domain/messages.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/messages/presentation/chat.dart';
import 'package:movera_rider/features/profile/application/account_deletion_controller.dart';
import 'package:movera_rider/features/profile/presentation/delete_account.dart';
import 'package:movera_rider/features/saved_places/presentation/add_place.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../plan_proofs/job19_support_server.dart';

const driver = MatchedDriver(
  id: 'd1',
  firstName: 'Anders',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'V60',
  vehicleColor: 'White',
  plate: 'ABC 123',
);

final ride = SupportRide(
  id: 'rsv_l10n',
  title: 'Arlanda Express',
  when: DateTime(2026, 10, 3, 14, 5),
  price: 522,
  image: 'missing.png',
);

/// The chat's server: ready answers, and a message that fails or hangs.
class _Wire implements TripMessagesTransport, TripChatExtras {
  @override
  Future<List<ChatMessage>> list(String tripId) async => const [];

  @override
  Future<ChatMessage> send(
    String tripId,
    String text, {
    required String idempotencyKey,
  }) async => text.startsWith('!')
      ? throw StateError('no network')
      : Completer<ChatMessage>().future;

  @override
  Future<ChatOptions> options(String tripId) async => const ChatOptions(
    quickRepliesOn: true,
    quickReplies: [
      ChatQuickReply(id: 'ok', text: {'en': 'OK!', 'sv': 'Okej!'}),
      ChatQuickReply(id: 'see', text: {'en': 'I see you'}),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _filledChat() {
  MessagesRepository.clearAllSessions();
  final store = MessagesRepository.forRide('trp_1');
  store.merge([
    ChatMessage(
      text: 'Hello! I am on my way.',
      sender: ChatMessageSender.driver,
      sentAt: DateTime(2026, 11, 23, 18, 22),
      messageId: 'm1',
    ),
    ChatMessage(
      text: 'Great, thank you! I stand by the big entrance.',
      sender: ChatMessageSender.rider,
      sentAt: DateTime(2026, 11, 23, 18, 23),
      messageId: 'm2',
    ),
  ]);
  return Chat(
    driverName: 'Anders',
    rideId: 'trp_1',
    driver: driver,
    controller: MessagesController(
      store: store,
      transport: _Wire(),
      rideId: 'trp_1',
    ),
  );
}

/// The server takes the request at once.
class _Deleted extends AccountDeletionController {
  @override
  Future<void> requestDeletion() async {}
}

Widget _withTickets({String status = 'open'}) {
  SupportServer()
    ..status = status
    ..unread = true
    ..say('tkt_1', 'Here is your answer.')
    ..install();
  return const SupportMessages();
}

/// The pages as they open first.
final helpPages = <String, Widget Function()>{
  'new_place': () => const AddPlace(),
  'delete_account': () => const DeleteAccountPage(),
  'help_articles': () => const HelpArticles(),
  'select_issue': () => SelectIssue(ride: ride),
  'help_message': () => SupportChat(ride: ride),
  'support_messages': () => const SupportMessages(),
  'chat': () => const Chat(),
};

/// The same pages with something on them; the drawings do not show these.
final filledHelpPages = <String, Widget Function()>{
  'new_place_gym': () => const AddPlace(),
  'delete_sent': () => DeleteAccountPage(controller: _Deleted()),
  'help_article': () => const HelpArticle(
    title: 'Lost something?',
    body: 'Write to us and we ask the driver.',
  ),
  'help_message_no_ride': () => const SupportChat(),
  'help_message_written': () => SupportChat(ride: ride),
  'support_tickets': _withTickets,
  'chat_filled': _filledChat,
  'chat_not_sent': _filledChat,
};

Future<void> _write(WidgetTester tester, String words) =>
    tester.enterText(find.byType(TextField).last, words);

final helpActs = <String, Future<void> Function(WidgetTester)>{
  'new_place_gym': (tester) async {
    await tester.enterText(find.byType(TextField).first, 'Friskis');
    final chips = find.descendant(
      of: find.byType(Wrap),
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(chips.first);
    await tester.tap(chips.first);
  },
  'delete_sent': (tester) async {
    // The black button at the end of the page.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PointerInterceptor).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-account-confirm')));
  },
  'help_message_written': (tester) => _write(tester, 'I left my bag.'),
  'chat_filled': (tester) => _write(tester, 'See you soon'),
  'chat_not_sent': (tester) async {
    await _write(tester, '! Where are you?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
  },
};
