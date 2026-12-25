import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'support_screens_server.dart';

/// A row of the rider's support list says when the last message came.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  final when = find.byKey(const ValueKey('support-ticket-when-tkt_1'));

  Future<void> open(WidgetTester tester, Map<String, Object?> more) async {
    final server = RideTicketServer();
    server.more = {...server.more, ...more};
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SupportTicketList(
                repository: SupportTicketRepository(api: server.api),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String stamp(DateTime local) => local.toUtc().toIso8601String();
  final year = DateTime.now().year;

  group('the date and time of the last message', () {
    for (final (code, day) in [
      ('en', '21 Dec'),
      ('sv', '21 dec.'),
      ('fr', '21 déc.'),
    ]) {
      testWidgets('$code: this year without the year', (tester) async {
        L10n.use(code);
        addTearDown(() => L10n.use('en'));
        await open(tester, {
          'lastMessageAt': stamp(DateTime(year, 12, 21, 21, 52)),
        });
        expect(tester.widget<Text>(when).data, '$day · 21:52');
      });
    }

    testWidgets('today it is the same', (tester) async {
      final now = DateTime.now();
      final at = DateTime(now.year, now.month, now.day, 8, 5);
      await open(tester, {'lastMessageAt': stamp(at)});
      expect(
        tester.widget<Text>(when).data,
        '${L10n.formatDate(at, 'd MMM')} · 08:05',
      );
    });

    testWidgets('another year is named', (tester) async {
      await open(tester, {
        'lastMessageAt': stamp(DateTime(year - 1, 3, 4, 9, 5)),
      });
      expect(tester.widget<Text>(when).data, '4 Mar ${year - 1} · 09:05');
    });

    for (final at in [null, 'soon']) {
      testWidgets('$at from the server: none made up', (tester) async {
        await open(tester, {'lastMessageAt': ?at});
        expect(find.text('Lost item'), findsOneWidget);
        expect(when, findsNothing);
      });
    }
  });
}
