import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';

import '../plan_proofs/job19_support_server.dart';

/// Found by the support chat run against the real server (2026-12-24): in a
/// chat longer than the screen, scrolled down, a new message froze the page.
/// Every message of one side had the same key in the list.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a long chat takes new messages and still scrolls to the last', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(393, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = SupportServer();
    void say(int n) => n.isOdd
        ? (server.messages['tkt_1'] ??= []).add({
            'messageId': 'r$n',
            'from': 'rider',
            'text': 'Message $n',
            'at': '2026-12-22T10:00:00Z',
          })
        : server.say('tkt_1', 'Message $n');
    for (var n = 1; n <= 12; n++) {
      say(n);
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
    final list = find.byType(SingleChildScrollView);
    await tester.drag(list, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Message 12'), findsOneWidget);

    for (var n = 13; n <= 20; n++) {
      say(n);
      SupportUpdates.ticketAnswered('tkt_1');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'message $n came');
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Message $n').hitTestable(), findsOneWidget);
    }
    // Every message is there once, in order, from the last to the first.
    var above = double.infinity;
    for (var n = 20; n >= 1; n--) {
      await tester.scrollUntilVisible(
        find.text('Message $n'),
        -60,
        scrollable: find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text('Message $n'), findsOneWidget);
      if (find.text('Message ${n + 1}').evaluate().isNotEmpty) {
        above = tester.getTopLeft(find.text('Message ${n + 1}')).dy;
        expect(tester.getTopLeft(find.text('Message $n')).dy, lessThan(above));
      }
    }
  });
}
