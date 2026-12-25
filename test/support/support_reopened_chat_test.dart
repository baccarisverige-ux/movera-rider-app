import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';

/// Support opens a closed chat again and no push comes: the page on the
/// screen finds out by itself.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  Finder key(String name) => find.byKey(ValueKey(name));
  final reply = key('support-ticket-reply');
  final comment = key('support-ticket-comment');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    addTearDown(SupportDraft.clear);
    server = SupportServer()
      ..status = 'resolved'
      ..say('tkt_1', 'We found it.')
      ..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SupportTicketThread(
                    ticketId: 'tkt_1',
                    repository: SupportTicketRepository(),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
  }

  testWidgets('opened again: he can write', (tester) async {
    await open(tester);
    expect(reply, findsNothing);
    server.status = 'open';
    await wait(tester);
    expect(reply, findsOneWidget);
    expect(key('support-ticket-closed'), findsNothing);
  });

  testWidgets('still closed: his stars and comment stay', (tester) async {
    await open(tester);
    await tester.tap(key('support-ticket-star-5'));
    await tester.pumpAndSettle();
    await tester.enterText(comment, 'Thank you');
    final reads = server.requests.length;
    await wait(tester);
    expect(server.requests.length, reads + 1);
    expect(find.text('Thank you'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(5));
    expect(key('support-ticket-new'), findsNothing);
  });

  testWidgets('opened again while he comments: his words stay', (tester) async {
    await open(tester);
    await tester.tap(key('support-ticket-star-5'));
    await tester.pumpAndSettle();
    await tester.enterText(comment, 'Thank you');
    server.status = 'open';
    await wait(tester);
    // The comment has its own field: it is not put into a message to Support,
    // and it is there again when the conversation is closed.
    expect(tester.widget<TextField>(reply).controller!.text, isEmpty);
    server.status = 'closed';
    await wait(tester);
    await tester.tap(key('support-ticket-star-5'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(comment).controller!.text, 'Thank you');
  });

  testWidgets('left: no more reads', (tester) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel(L10n.current.back));
    await tester.pumpAndSettle();
    final reads = server.requests.length;
    await tester.pump(const Duration(minutes: 3));
    expect(server.requests.length, reads);
  });
}
