import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';

import '../plan_proofs/job19_support_server.dart';

/// SC-14: the support chat opens at the newest message, follows a new
/// answer at the end, and does not jump when the rider has scrolled up.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  void say(int n, [String? text]) => n.isOdd
      ? (server.messages['tkt_1'] ??= []).add({
          'messageId': 'r$n',
          'from': 'rider',
          'text': text ?? 'Message $n',
          'at': '2026-12-22T10:00:00Z',
        })
      : server.say('tkt_1', text ?? 'Message $n');

  Future<void> open(WidgetTester tester, int count, {String? text}) async {
    tester.view
      ..physicalSize = const Size(393, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = SupportServer()
      ..onPost = (request) async {
        say(13);
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
    for (var n = 1; n <= count; n++) {
      say(n, text);
    }
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: SupportTicketThread(
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(api: server.api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, int n) async {
    say(n);
    SupportUpdates.ticketAnswered('tkt_1');
    await tester.pumpAndSettle();
  }

  final chat = find.ancestor(
    of: find.text('Message 2', skipOffstage: false),
    matching: find.byType(Scrollable),
  );
  double left(WidgetTester tester) {
    final p = tester.state<ScrollableState>(chat.first).position;
    return p.maxScrollExtent - p.pixels;
  }

  testWidgets('opens at the newest message, from the first frame', (
    tester,
  ) async {
    await open(tester, 12);
    expect(find.text('Message 12').hitTestable(), findsOneWidget);
    expect(find.text('Message 1').hitTestable(), findsNothing);
    expect(left(tester), 0);
  });

  testWidgets('at the end it follows a new answer', (tester) async {
    await open(tester, 12);
    for (var n = 13; n <= 16; n++) {
      await answer(tester, n);
      expect(find.text('Message $n').hitTestable(), findsOneWidget);
      expect(left(tester), 0);
    }
  });

  testWidgets('scrolled up, a new answer moves nothing', (tester) async {
    await open(tester, 12);
    await tester.drag(chat.first, const Offset(0, 300));
    await tester.pumpAndSettle();
    final seen = find.text('Message 6');
    final at = tester.getTopLeft(seen).dy;
    await answer(tester, 13);
    expect(tester.getTopLeft(seen).dy, at);
    // Back at the end, the next one is followed again.
    await tester.drag(chat.first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    await answer(tester, 14);
    expect(find.text('Message 14').hitTestable(), findsOneWidget);
  });

  testWidgets('his own message is shown, also from higher up', (tester) async {
    await open(tester, 12);
    await tester.drag(chat.first, const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('support-ticket-reply')),
      'Message 13',
    );
    await tester.tap(find.byKey(const ValueKey('support-ticket-reply-send')));
    await tester.pumpAndSettle();
    expect(find.text('Message 13').hitTestable(), findsOneWidget);
    expect(left(tester), 0);
  });

  testWidgets('the keyboard keeps the newest message in sight', (tester) async {
    await open(tester, 12);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    await tester.pumpAndSettle();
    expect(find.text('Message 12').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'a short chat stands on the write bar; one long message is read from '
    'its beginning',
    (tester) async {
      await open(tester, 2);
      final reply = find.byKey(const ValueKey('support-ticket-reply'));
      expect(
        tester.getTopLeft(reply).dy -
            tester.getBottomLeft(find.text('Message 2')).dy,
        inInclusiveRange(20, 80),
      );
      await tester.pumpWidget(const SizedBox());
      await open(tester, 1, text: List.filled(400, 'word').join(' '));
      final p = tester
          .state<ScrollableState>(
            find
                .ancestor(
                  of: find.textContaining('word word'),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      expect(p.maxScrollExtent, greaterThan(0));
      expect(p.pixels, 0);
    },
  );
}
