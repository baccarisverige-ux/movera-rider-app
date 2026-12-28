import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_support_server.dart';

/// Plan job 19, R-contract (contract 0.18.231): the unread mark, automatic
/// messages, and the finished chat with stars as in the approved picture.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  final dot = find.byKey(const ValueKey('support-ticket-unread-tkt_1'));
  final comment = find.byKey(const ValueKey('support-ticket-comment'));
  final send = find.byKey(const ValueKey('support-ticket-comment-send'));
  Finder star(int n) => find.byKey(ValueKey('support-ticket-star-$n'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> thread(WidgetTester tester) => pump(
    tester,
    SupportTicketThread(
      ticketId: 'tkt_1',
      repository: SupportTicketRepository(),
    ),
  );

  void answerWithFeedback(String text) => server.onPost = (request) async {
    server.feedback = {'stars': 4, 'text': text, 'at': '2026-12-22T11:00:00Z'};
    return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
  };

  testWidgets('a new answer has a mark in the list until it is opened', (
    tester,
  ) async {
    server
      ..unread = true
      ..say('tkt_1', 'Here is your answer.');
    await pump(tester, const SupportMessages());
    expect(dot, findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(L10n.current.notificationUnread)),
      findsOneWidget,
    );
    server.unread = false; // The server marks it read when it is opened.
    await tester.tap(find.byKey(const ValueKey('support-ticket-tkt_1')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(dot, findsNothing);
  });

  testWidgets('no colour of Flutter itself on the support pages', (
    tester,
  ) async {
    await pump(tester, const SupportMessages());
    // Owner 2026-12-25 (chat-2): a white card, the chat's own top.
    expect(find.byType(Card), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('support-tickets')),
        matching: find.byType(SupportPicture),
      ),
      findsOneWidget,
    );

    for (var i = 0; i < 20; i++) {
      server.say('tkt_1', 'Answer number $i');
    }
    await thread(tester);
    // It opens at the newest message (SC-14): scrolled up a little, there is
    // still text under the top.
    final chat = find.byType(SingleChildScrollView);
    await tester.drag(chat, const Offset(0, 300));
    await tester.pumpAndSettle();
    final scroll = tester.widget<SingleChildScrollView>(chat).controller!;
    expect(scroll.position.extentBefore, greaterThan(0));
    expect(scroll.position.extentAfter, greaterThan(0));
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(SupportChatPage), findsOneWidget);
    final button = tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('support-ticket-reply-send')),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(button.color, const Color(0xFFF1F3F6));
  });

  testWidgets('no mark when support has not written', (tester) async {
    await pump(tester, const SupportMessages());
    expect(dot, findsNothing);
  });

  testWidgets('automatic messages are from Movera Support', (tester) async {
    server
      ..auto('tkt_1', 'person_wrote', 'Thank you for your message.')
      ..auto('tkt_1', 'support_took', 'I will help you.', name: 'Kim');
    await thread(tester);
    // chat-2-5: Kim stands in the top bar, over "Movera Support"; the time
    // alone is under each bubble.
    final top = find.byType(MergeSemantics).first;
    for (final words in ['Kim', 'Movera Support']) {
      expect(
        find.descendant(of: top, matching: find.text(words)),
        findsOneWidget,
      );
      expect(find.text(words), findsOneWidget);
    }
    expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsNWidgets(2));
  });

  group('a finished chat', () {
    setUp(() {
      server.status = 'resolved';
      server.auto('tkt_1', 'finished', 'Your conversation is now finished.');
    });

    testWidgets('stars and a comment go to the server', (tester) async {
      await thread(tester);
      expect(find.text('How was our support?'), findsOneWidget);
      expect(find.text('Leave a comment (optional)'), findsOneWidget);
      // The finished message says it already.
      expect(find.text(L10n.current.supportTicketClosedNote), findsNothing);
      answerWithFeedback('Quick help');
      await tester.tap(star(4));
      await tester.enterText(comment, 'Quick help');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(server.bodyOf(server.posts.single), {
        'stars': 4,
        'text': 'Quick help',
      });
      expect(find.text(L10n.current.supportCommentThanks), findsOneWidget);
      expect(star(4), findsNothing);
    });

    testWidgets('stars alone are enough', (tester) async {
      await thread(tester);
      answerWithFeedback('');
      await tester.tap(star(4));
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(server.bodyOf(server.posts.single), {'stars': 4});
      expect(find.text(L10n.current.supportRatingThanks), findsOneWidget);
    });

    testWidgets('reads Closed, and no New ticket', (tester) async {
      await thread(tester);
      expect(find.text('Closed'), findsOneWidget);
      final again = find.byKey(const ValueKey('support-ticket-new'));
      expect(again, findsNothing);
      await tester.enterText(comment, 'Great');
      await tester.pump();
      expect(again, findsNothing);
      await pump(tester, const SupportMessages());
      expect(find.text('Closed'), findsOneWidget);
    });

    testWidgets('words he had not sent are no comment on the support', (
      tester,
    ) async {
      server.status = 'open';
      await thread(tester);
      await tester.enterText(
        find.byKey(const ValueKey('support-ticket-reply')),
        'My phone is 070',
      );
      server.status = 'resolved';
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(comment).controller!.text, isEmpty);
      expect(find.text('My phone is 070'), findsOneWidget);
      answerWithFeedback('');
      await tester.ensureVisible(star(5));
      await tester.tap(star(5));
      await tester.pump();
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(server.bodyOf(server.posts.single), {'stars': 5});
      // They still go along to a new message.
      final again = find.byKey(const ValueKey('support-ticket-new'));
      await tester.ensureVisible(again);
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('support-message-field')),
            )
            .controller!
            .text,
        'My phone is 070',
      );
    });

    testWidgets('support opens the chat again: his comment is still there', (
      tester,
    ) async {
      await thread(tester);
      await tester.tap(star(4));
      await tester.enterText(comment, 'Thank you');
      await tester.pump();
      server
        ..status = 'open'
        ..onPost = (_) async => SupportServer.refuse(
          409,
          'invalid_transition',
          'ticket_not_solved',
        );
      await tester.tap(send);
      await tester.pumpAndSettle();
      final reply = find.byKey(const ValueKey('support-ticket-reply'));
      expect(tester.widget<TextField>(reply).controller!.text, 'Thank you');
    });

    testWidgets('a comment is there again after closing the page', (
      tester,
    ) async {
      await thread(tester);
      await tester.enterText(comment, 'Quick help');
      await tester.pumpAndSettle();
      await pump(tester, const SizedBox());
      await thread(tester);
      expect(tester.widget<TextField>(comment).controller!.text, 'Quick help');
    });

    testWidgets('Send waits for the stars', (tester) async {
      await thread(tester);
      await tester.enterText(comment, 'Quick help');
      await tester.pump();
      await tester.tap(send, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(server.posts, isEmpty);
    });

    testWidgets('a lost answer: stars and words stay, same key', (
      tester,
    ) async {
      await thread(tester);
      server.onPost = (_) async => http.Response('{}', 500);
      await tester.tap(star(2));
      await tester.enterText(comment, 'Slow');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text(L10n.current.supportReplyFailed), findsOneWidget);
      expect(find.text('Slow'), findsOneWidget);
      answerWithFeedback('Slow');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(server.keys.toSet(), hasLength(1));
      expect(server.bodyOf(server.posts.last)['stars'], 2);
    });

    testWidgets('already given on another phone: thanks', (tester) async {
      await thread(tester);
      server.onPost = (_) async {
        server.feedback = {
          'stars': 5,
          'text': '',
          'at': '2026-12-22T11:00:00Z',
        };
        return SupportServer.refuse(409, 'conflict', 'feedback_given');
      };
      await tester.tap(star(4));
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text(L10n.current.supportRatingThanks), findsOneWidget);
      expect(find.text(L10n.current.supportReplyFailed), findsNothing);
    });

    testWidgets('support opened it again meanwhile: the rider can write', (
      tester,
    ) async {
      await thread(tester);
      server.onPost = (_) async {
        server.status = 'open';
        return SupportServer.refuse(
          409,
          'invalid_transition',
          'ticket_not_solved',
        );
      };
      await tester.tap(star(4));
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('support-ticket-reply')),
        findsOneWidget,
      );
      expect(find.text(L10n.current.supportReplyFailed), findsNothing);
    });

    testWidgets('small phone with the keyboard up: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.reset);
      await thread(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
