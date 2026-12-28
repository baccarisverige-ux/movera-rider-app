import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';
import 'support_screens_server.dart' show supportFirstText;

/// Contract 0.18.305 `supportDesk.joinedLine`: who came into the chat is a
/// small line in the middle, not a message.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;
  final line = find.byKey(const ValueKey('support-joined-line'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    double text = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: SupportTicketThread(
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The small grey pill round it (chat-2-5).
  Color? pill(WidgetTester tester) =>
      (tester
                  .widget<Container>(
                    find
                        .ancestor(of: line, matching: find.byType(Container))
                        .first,
                  )
                  .decoration!
              as BoxDecoration)
          .color;

  for (final (code, sentence) in [
    ('en', 'Muhammad has joined the conversation'),
    ('sv', 'Muhammad har gått med i konversationen'),
    ('fr', 'Muhammad a rejoint la conversation'),
  ]) {
    testWidgets('$code: the server\'s sentence, no bubble', (tester) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      server.auto('tkt_1', 'support_joined', sentence, name: 'Muhammad');
      for (final (size, text) in [
        (const Size(402, 874), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 3.12),
      ]) {
        await open(tester, size: size, text: text);
        expect(tester.takeException(), isNull);
        expect(tester.widget<Text>(line).data, sentence);
        expect(pill(tester), const Color(0xFFF4F5F8));
        // Who has joined stands in the top bar.
        expect(find.text('Muhammad'), findsOneWidget);
        expect(find.byType(SupportBubble), findsNothing);
        expect(tester.getCenter(line).dx, closeTo(size.width / 2, 1));
        // No sender and no time beside it.
        expect(find.textContaining(' · '), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('a staff member without a name: Movera Support', (tester) async {
    const sentence = 'Movera Support has joined the conversation';
    server.auto('tkt_1', 'support_joined', sentence);
    await open(tester);
    expect(tester.widget<Text>(line).data, sentence);
    expect(pill(tester), const Color(0xFFF4F5F8));
    expect(find.text('Movera Support'), findsOneWidget);
  });

  testWidgets('each one who comes has a line, in the server\'s order', (
    tester,
  ) async {
    server
      ..auto('tkt_1', 'support_joined', 'Anna has joined', name: 'Anna')
      ..say('tkt_1', 'I look at your ride.')
      ..auto('tkt_1', 'support_joined', 'Bo has joined', name: 'Bo')
      ..auto('tkt_1', 'support_joined', 'Anna has joined', name: 'Anna');
    await open(tester);
    expect(line, findsNWidgets(3));
    expect(find.byType(SupportBubble), findsOneWidget);
    final bubble = tester.getCenter(find.byType(SupportBubble)).dy;
    expect(tester.getCenter(line.first).dy, lessThan(bubble));
    expect(tester.getCenter(line.last).dy, greaterThan(bubble));
  });

  testWidgets('a word of a later server is an ordinary message', (
    tester,
  ) async {
    server.auto('tkt_1', 'support_left', 'Anna has left', name: 'Anna');
    await open(tester);
    expect(line, findsNothing);
    expect(find.widgetWithText(SupportBubble, 'Anna has left'), findsOneWidget);
  });

  testWidgets('beside one long message the page still opens at its start', (
    tester,
  ) async {
    (server.messages['tkt_1'] ??= []).add({
      'messageId': 'r1',
      'from': 'rider',
      'text': 'A long story. ' * 200,
      'at': '2026-12-22T10:00:00Z',
    });
    server.auto('tkt_1', 'support_joined', 'Anna has joined', name: 'Anna');
    await open(tester);
    final scroll = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    expect(scroll.position.pixels, 0);
  });

  testWidgets('standing first, the rider\'s ride is still read', (
    tester,
  ) async {
    server.auto('tkt_1', 'support_joined', 'Anna has joined', name: 'Anna');
    server.messages['tkt_1']!.add({
      'messageId': 'r1',
      'from': 'rider',
      'text': supportFirstText,
      'at': '2026-12-22T10:00:00Z',
    });
    await open(tester);
    expect(
      find.widgetWithText(SupportBubble, 'I lost my phone'),
      findsOneWidget,
    );
  });
}
