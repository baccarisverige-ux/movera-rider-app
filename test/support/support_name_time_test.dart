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

/// Approved picture chat-2-5: the time stands under the bubble, and who wrote
/// stands in the top bar; an earlier one also under his own bubble.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;

  void add(String from, String text, Object? at, {String? name}) =>
      (server.messages['tkt_1'] ??= []).add({
        'messageId': 'm$text',
        'from': from,
        'text': text,
        'at': at,
        'supportName': ?name,
      });

  /// 22:10 on this phone's clock, as the server writes it.
  String clock(int hour, int minute) =>
      DateTime(2026, 12, 21, hour, minute).toUtc().toIso8601String();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: SupportTicketThread(
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (code, movera) in [
    ('en', 'Movera Support'),
    ('sv', 'Movera Support'),
    ('fr', 'Support Movera'),
  ]) {
    testWidgets('$code: under the bubble, on the phone\'s clock', (
      tester,
    ) async {
      L10n.use(code);
      addTearDown(() => L10n.use('en'));
      add('rider', 'mine', clock(21, 52));
      add('support', 'before', clock(22, 9), name: 'Anna');
      add('support', 'theirs', clock(22, 10), name: 'Muhammad');
      add('support', 'noname', clock(22, 11));
      await open(tester);
      for (final (text, below) in [
        ('mine', '21:52'),
        ('before', 'Anna · 22:09'),
        ('theirs', '22:10'),
        ('noname', '22:11'),
      ]) {
        final bubble = find.widgetWithText(SupportBubble, text);
        final line = find.descendant(of: bubble, matching: find.text(below));
        expect(line, findsOneWidget, reason: text);
        expect(
          tester.getTopLeft(line).dy,
          greaterThan(tester.getBottomLeft(find.text(text)).dy),
        );
      }
      // The rider's own stands at the right, Movera's at the left.
      expect(
        tester.getCenter(find.text('21:52')).dx,
        greaterThan(tester.getCenter(find.text('22:10')).dx),
      );
      for (final name in ['Muhammad', movera]) {
        expect(find.text(name), findsOneWidget);
        expect(
          tester.getBottomLeft(find.text(name)).dy,
          lessThan(tester.getTopLeft(find.text('mine')).dy),
        );
      }
    });
  }

  testWidgets('a message without a time has none made up', (tester) async {
    add('rider', 'mine', null);
    add('support', 'theirs', null, name: 'Anna');
    await open(tester);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);
  });

  testWidgets('an e-mail is never shown as a name', (tester) async {
    add('support', 'theirs', clock(9, 5), name: 'someone@example.test');
    await open(tester);
    expect(find.text('09:05'), findsOneWidget);
    expect(find.text('Movera Support'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
  });
}
