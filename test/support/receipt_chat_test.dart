import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support_screens_server.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Owner 2026-12-25 23:38: "Report an issue" on the receipt is the same chat
/// page as every other support chat. 23:42: the card keeps all its lines.
/// 23:29: what was said before somebody joins stays above that line.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
    addTearDown(() => L10n.use('en'));
  });

  Future<void> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        key: UniqueKey(),
        builder: (_, _) => MaterialApp(home: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget receipt() => Scaffold(
    body: SingleChildScrollView(
      child: RideCompletedTripDetail(
        rideId: 'trp_abc123',
        receiptLoader: (_) async => null,
        receiptRetryDelays: const [],
        controller: RideCompleteController(
          disputes: RideDisputeRepository(api: server.api),
          trips: const TripReceiptRepository(
            receipt: TripReceipt(
              pickup: 'Odenplan',
              destination: 'Slussen',
              total: '122 kr',
              method: 'Cash',
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  final report = _key('receipt-report-issue');
  final field = _key('receipt-dispute-detail');
  final send = _key('receipt-dispute-submit');
  Finder onCard(String words) => find.descendant(
    of: find.byType(SupportRideCard),
    matching: find.text(words),
  );
  Finder ticks(Finder of) =>
      find.descendant(of: of, matching: _key('support-sent-ticks'));

  for (final code in L10n.codes) {
    testWidgets('$code: the chat page, the same request, the conversation', (
      tester,
    ) async {
      L10n.use(code);
      server.onPost = (request) async {
        final sent = server.bodyOf(request);
        server
          ..more = {'subject': sent['subject'], 'category': sent['category']}
          ..write(sent['text'] as String);
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
      await pump(tester, receipt());
      await tap(tester, report);
      final l = L10n.current;
      expect(find.byType(SupportChatPage), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      for (final line in [
        '#ABC123',
        'Odenplan',
        'Slussen',
        '122 kr · ${l.payCash}',
        l.reportReceiptIssue,
      ]) {
        expect(onCard(line), findsOneWidget, reason: line);
      }
      expect(find.text(l.rideHelpTellUs), findsOneWidget);
      expect(find.text(l.reportReceiptIssueHint), findsOneWidget);
      await tester.enterText(field, 'The total is wrong');
      await tester.pump();
      await tap(tester, send);
      // As the sheet sent it: his words alone, on Payment, with the trip.
      final body = server.bodyOf(server.posts.single);
      expect(body['text'], 'The total is wrong');
      expect(body['subject'], 'The total is wrong');
      expect(body['category'], 'payment');
      expect(body['tripId'], 'trp_abc123');
      expect(find.byType(SupportTicketThread), findsOneWidget);
      final words = find.widgetWithText(SupportBubble, 'The total is wrong');
      expect(ticks(words), findsOneWidget);
      // The server does not have the title: no ticks there.
      expect(_key('support-chosen'), findsOneWidget);
      expect(_key('support-sent-ticks'), findsOneWidget);
      await tap(tester, _key('support-chat-close'));
      expect(report.hitTestable(), findsOneWidget);
    });
  }

  testWidgets('the ride just finished: its type and hour on the card too', (
    tester,
  ) async {
    LastCompletedRide.remember(
      RideSnapshot(
        status: RideStatus.tripCompleted,
        rideId: 'trp_abc123',
        pickupAddress: 'Odenplan',
        destinationAddress: 'Slussen',
        pickupLat: 59.34,
        pickupLng: 18.05,
        destinationLat: 59.31,
        destinationLng: 18.04,
        rideType: 'Comfort',
        price: 122,
        paymentMethod: 'Cash',
        savedAt: DateTime(2026, 12, 21, 21, 38),
      ),
    );
    addTearDown(LastCompletedRide.clear);
    await pump(tester, receipt());
    await tap(tester, report);
    expect(onCard('Comfort · #ABC123'), findsOneWidget);
    expect(onCard('Mon, 21 Dec · 21:38'), findsOneWidget);
  });

  testWidgets('without words: its title is sent and shown once', (
    tester,
  ) async {
    server.onPost = (request) async {
      server.write(server.bodyOf(request)['text'] as String);
      return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
    };
    await pump(tester, receipt());
    await tap(tester, report);
    await tap(tester, send);
    final title = L10n.current.reportReceiptIssue;
    expect(server.bodyOf(server.posts.single)['text'], title);
    expect(find.widgetWithText(SupportBubble, title), findsNothing);
    expect(find.widgetWithText(SupportChoicePill, title), findsOneWidget);
    expect(_key('support-sent-ticks'), findsOneWidget);
  });

  testWidgets('a failed send: said, the words stay, also after leaving', (
    tester,
  ) async {
    server.onPost = (_) async => http.Response('{}', 500);
    await pump(tester, receipt());
    await tap(tester, report);
    await tester.enterText(field, 'Twice');
    await tester.pump();
    await tap(tester, send);
    expect(_key('receipt-dispute-error'), findsOneWidget);
    expect(find.text(L10n.current.issueSubmitFailed), findsOneWidget);
    await tap(tester, find.byType(RiderBackMark));
    await tap(tester, report);
    expect(find.text('Twice'), findsOneWidget);
    await tap(tester, send);
    expect(server.posts, hasLength(2));
  });

  group('the ride card', () {
    testWidgets('keeps every line, and the topic after his choice', (
      tester,
    ) async {
      await pump(
        tester,
        RideHelpScreen(
          ride: supportTrip('trp_abc123'),
          startedAt: DateTime(2026, 12, 21, 21, 16),
          endedAt: DateTime(2026, 12, 21, 21, 38),
        ),
      );
      final lines = [
        'Movera · #ABC123',
        'Mon, 21 Dec · 21:16 – 21:38',
        'Sergels torg 1, 111 57 Stockholm',
        'Odenplan 2, 113 22 Stockholm',
        '259,00 kr · Apple Pay',
      ];
      for (final line in lines) {
        expect(onCard(line), findsOneWidget, reason: line);
      }
      expect(onCard('Lost item'), findsNothing);
      await tap(tester, _key('ride-help-choice-lost_item'));
      expect(onCard('Lost item'), findsOneWidget);
      await tester.enterText(_key('ride-help-message'), 'My bag');
      await tester.pump();
      await tap(tester, _key('ride-help-send'));
      expect(find.byType(SupportTicketThread), findsOneWidget);
      for (final line in lines) {
        expect(onCard(line), findsOneWidget, reason: line);
      }
      // What is sent has the hour as before.
      expect(
        server.bodyOf(server.posts.single)['text'],
        contains('Mon, 21 Dec · 21:38\n'),
      );
    });

    testWidgets('the start is not known: only the hour the app has', (
      tester,
    ) async {
      await pump(tester, RideHelpScreen(ride: supportTrip('trp_abc123')));
      expect(onCard('Mon, 21 Dec · 21:38'), findsOneWidget);
    });

    testWidgets('a conversation opened later', (tester) async {
      server
        ..more = {...server.more, 'tripId': 'trp_abc123'}
        ..write(supportFirstText);
      await pump(
        tester,
        SupportTicketThread(
          ticketId: 'tkt_1',
          repository: SupportTicketRepository(),
        ),
      );
      for (final line in [
        'Movera · #ABC123',
        'Mon, 21 Dec · 21:38',
        'Sergels torg 1, 111 57 Stockholm',
        'Odenplan 2, 113 22 Stockholm',
        '3,00 kr · Apple Pay',
        'Lost item',
      ]) {
        expect(onCard(line), findsOneWidget, reason: line);
      }
    });
  });

  testWidgets('a second person joins: the whole talk stays, in its order', (
    tester,
  ) async {
    void joined(String name) => server.auto(
      'tkt_1',
      'support_joined',
      '$name has joined the conversation',
      name: name,
    );
    void says(String name, String words) =>
        (server.messages['tkt_1'] ??= []).add({
          'messageId': 'm$words',
          'from': 'support',
          'text': words,
          'at': '2026-12-22T10:00:00Z',
          'supportName': name,
        });
    server.write('First words');
    server.auto('tkt_1', 'person_wrote', 'We have received your message.');
    joined('Muhammad');
    says('Muhammad', 'I will look.');
    server.write('Thank you');
    joined('Anna');
    says('Anna', 'I go on here.');
    const talk = [
      'First words',
      'We have received your message.',
      'Muhammad has joined the conversation',
      'I will look.',
      'Thank you',
      'Anna has joined the conversation',
      'I go on here.',
    ];
    // Also after the page was closed and opened again.
    for (var i = 0; i < 2; i++) {
      await pump(
        tester,
        SupportTicketThread(
          ticketId: 'tkt_1',
          repository: SupportTicketRepository(),
        ),
      );
      var above = 0.0;
      for (final words in talk) {
        expect(find.text(words), findsOneWidget, reason: words);
        final at = tester.getTopLeft(find.text(words)).dy;
        expect(at, greaterThan(above), reason: words);
        above = at;
      }
      // The top bar: the newest one, with the first letter. No name under a
      // bubble.
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('Muhammad'), findsNothing);
      expect(find.textContaining('Muhammad ·'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
    expect(find.byType(SupportChat), findsNothing);
  });
}
