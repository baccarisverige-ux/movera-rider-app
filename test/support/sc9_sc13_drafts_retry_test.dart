import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';

/// Order 3B 12:05 UTC 24 Dec (owner 12:02 "track each kind"), given to 3A
/// by 3B at 13:15: SC-9, the words written in a support chat are kept per
/// chat on the phone (page or app closed), cleared at sign-out and after
/// sending; SC-13, Try again when a chat does not load. No new look, only
/// words that exist.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  final reply = find.byKey(const ValueKey('support-ticket-reply'));
  final replySend = find.byKey(const ValueKey('support-ticket-reply-send'));
  final field = find.byKey(const ValueKey('support-message-field'));
  final fieldSend = find.byKey(const ValueKey('support-message-send'));

  Widget thread(String id) => MaterialApp(
    home: SupportTicketThread(
      ticketId: id,
      repository: SupportTicketRepository(),
    ),
  );

  final ride = SupportRide(
    id: 'ondemand-trp_1',
    title: 'Till Odenplan',
    when: DateTime(2026, 12, 23, 22, 32),
    price: 54,
    image: 'assets/images/rides/movera.webp',
  );

  Widget chat({String? topic = 'lost_item', SupportRide? on}) => MaterialApp(
    home: SupportChat(ride: on ?? ride, topic: topic),
  );

  /// The page closes: an empty screen in its place, then the app is
  /// "opened again" (memory gone, the phone's store kept).
  Future<void> closeAndReopen(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(const SizedBox());
    SupportDraft.forgetMemory();
    await tester.pumpWidget(page);
    await tester.pumpAndSettle();
  }

  group('SC-9 the reply box of a ticket', () {
    testWidgets('the words are there again after closing the page and app', (
      tester,
    ) async {
      await tester.pumpWidget(thread('tkt_1'));
      await tester.pumpAndSettle();
      await tester.enterText(reply, 'My bag is blue');
      await tester.pumpAndSettle();
      await closeAndReopen(tester, thread('tkt_1'));
      expect(
        tester.widget<TextField>(reply).controller!.text,
        'My bag is blue',
      );
    });

    testWidgets('each chat keeps its own words', (tester) async {
      await tester.pumpWidget(thread('tkt_1'));
      await tester.pumpAndSettle();
      await tester.enterText(reply, 'For ticket one');
      await tester.pumpAndSettle();
      await closeAndReopen(tester, thread('tkt_2'));
      expect(tester.widget<TextField>(reply).controller!.text, isEmpty);
      await closeAndReopen(tester, thread('tkt_1'));
      expect(
        tester.widget<TextField>(reply).controller!.text,
        'For ticket one',
      );
    });

    testWidgets('sent: the words are gone (the server took them)', (
      tester,
    ) async {
      await tester.pumpWidget(thread('tkt_1'));
      await tester.pumpAndSettle();
      await tester.enterText(reply, 'Thank you');
      await tester.pumpAndSettle();
      await tester.tap(replySend);
      await tester.pumpAndSettle();
      expect(server.posts, hasLength(1));
      await closeAndReopen(tester, thread('tkt_1'));
      expect(tester.widget<TextField>(reply).controller!.text, isEmpty);
    });

    testWidgets('not sent (the server fails): the words stay', (tester) async {
      server.onPost = (_) async => http.Response('{}', 503);
      await tester.pumpWidget(thread('tkt_1'));
      await tester.pumpAndSettle();
      await tester.enterText(reply, 'Still here');
      await tester.pumpAndSettle();
      await tester.tap(replySend);
      await tester.pumpAndSettle();
      await closeAndReopen(tester, thread('tkt_1'));
      expect(tester.widget<TextField>(reply).controller!.text, 'Still here');
    });
  });

  group('SC-9 the new message box', () {
    testWidgets('kept per chat after closing the page and app', (tester) async {
      await tester.pumpWidget(chat());
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Left my umbrella');
      await tester.pumpAndSettle();
      await closeAndReopen(tester, chat(topic: 'payment'));
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await closeAndReopen(tester, chat());
      expect(
        tester.widget<TextField>(field).controller!.text,
        'Left my umbrella',
      );
    });

    testWidgets('sent: gone, and the ticket carries the words', (tester) async {
      await tester.pumpWidget(chat());
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Left my umbrella');
      await tester.pumpAndSettle();
      await tester.tap(fieldSend);
      await tester.pumpAndSettle();
      final body = jsonDecode(server.posts.single.body) as Map;
      expect(body['text'], 'Left my umbrella');
      await closeAndReopen(tester, chat());
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    });
  });

  testWidgets('SC-9 sign-out clears every kept chat', (tester) async {
    await tester.pumpWidget(thread('tkt_1'));
    await tester.pumpAndSettle();
    await tester.enterText(reply, 'Private words');
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(UserDataWipe.run);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.contains('support_draft')), isEmpty);
    await tester.pumpWidget(thread('tkt_1'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(reply).controller!.text, isEmpty);
  });

  group('SC-13 a chat that does not load', () {
    testWidgets('shows Try again; it reads again and opens the chat', (
      tester,
    ) async {
      server.readsFail = true;
      await tester.pumpWidget(thread('tkt_1'));
      await tester.pumpAndSettle();
      expect(find.text(L10n.current.supportTicketsFailed), findsOneWidget);
      final retry = find.widgetWithText(TextButton, L10n.current.retry);
      expect(retry, findsOneWidget);
      server.readsFail = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text(L10n.current.supportTicketsFailed), findsNothing);
      expect(reply, findsOneWidget);
    });
  });
}
