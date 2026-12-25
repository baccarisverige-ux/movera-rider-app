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

  group('the last words and who wrote them', () {
    final words = find.byKey(const ValueKey('support-ticket-last-tkt_1'));
    Map<String, Object?> last(String from, String text, {String? auto}) => {
      'lastMessage': {
        'messageId': 'm9',
        'from': from,
        'text': text,
        'at': '2026-12-22T21:52:00Z',
        'auto': ?auto,
      },
    };

    for (final (code, mine, theirs) in [
      ('en', 'You: Thanks', 'Movera Support: Found it.'),
      ('sv', 'Du: Thanks', 'Movera Support: Found it.'),
      ('fr', 'Vous\u00a0: Thanks', 'Support Movera\u00a0: Found it.'),
    ]) {
      testWidgets(code, (tester) async {
        L10n.use(code);
        addTearDown(() => L10n.use('en'));
        await open(tester, last('rider', 'Thanks'));
        expect(tester.widget<Text>(words).data, mine);
        await tester.pumpWidget(const SizedBox());
        await open(tester, last('support', 'Found\n it.'));
        expect(tester.widget<Text>(words).data, theirs);
      });
    }

    testWidgets('without the ride under his own words', (tester) async {
      await open(tester, last('rider', supportFirstText));
      expect(tester.widget<Text>(words).data, 'You: I lost my phone');
    });

    testWidgets('an unknown automatic word is an ordinary message', (
      tester,
    ) async {
      await open(tester, last('support', 'Hello', auto: 'later_kind'));
      expect(tester.widget<Text>(words).data, 'Movera Support: Hello');
    });

    for (final (name, more) in [
      ('an older server names none', const <String, Object?>{}),
      ('an empty one', last('rider', ' ')),
      (
        'who joined is not somebody\'s words',
        last(
          'support',
          'Anna has joined the conversation',
          auto: 'support_joined',
        ),
      ),
    ]) {
      testWidgets('$name: the row as before', (tester) async {
        await open(tester, more);
        expect(find.text('Lost item'), findsOneWidget);
        expect(words, findsNothing);
      });
    }

    testWidgets('long words take two lines, also on a small phone', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, last('support', 'We are asking the driver. ' * 12));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(words).height, lessThan(40));
    });
  });
}
