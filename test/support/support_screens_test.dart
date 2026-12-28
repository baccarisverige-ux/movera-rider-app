import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_marks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';
import 'support_screens_server.dart';

/// The rider's support screens (owner 2026-12-25; pictures support-messages-1,
/// support-thread-1, support-thread-closed-1, help-ride-first-1 and
/// help-ride-filter-3).
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = RideTicketServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
    addTearDown(() => L10n.use('en'));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(390, 844),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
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

  Future<void> tap(WidgetTester tester, String key) async {
    // In the middle: not under the page's fixed top.
    await Scrollable.ensureVisible(tester.element(_key(key)), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  group('the ride in the first message', () {
    test('is read in every language, as Get help writes it', () {
      for (final code in L10n.codes) {
        L10n.use(code);
        final ride = supportTrip('trp_1');
        final written = '${RideHelpScreen.prefill(L10n.current, ride)}Hej\nhej';
        final read = SupportRideDetails.read(written);
        expect(read, isNotNull, reason: code);
        expect(read!.words, 'Hej\nhej');
        expect(read.ride.from, 'Sergels torg 1, 111 57 Stockholm');
        expect(read.ride.to, 'Odenplan 2, 113 22 Stockholm');
        expect(read.ride.money, '259,00 kr · Apple Pay');
        expect(read.ride.tellsOf(ride), isTrue, reason: code);
        // The reader's language does not matter.
        L10n.use('en');
        expect(SupportRideDetails.read(written)!.words, 'Hej\nhej');
      }
    });

    test('every price and payment the app writes is read', () {
      for (final code in L10n.codes) {
        L10n.use(code);
        for (final ride in [
          for (final cancelled in [true, false])
            for (final price in [0.0, 3.0, 1259.5])
              supportRide('trp_1', price: price, cancelled: cancelled),
        ]) {
          final text = SupportRideDetails.message(
            ride.reservation!,
            SupportRideDetails.priceOf(ride),
            'Hi',
          );
          final read = SupportRideDetails.read(text);
          expect(read?.words, 'Hi', reason: text);
          expect(read!.ride.price, SupportRideDetails.priceOf(ride));
        }
      }
    });

    test('when in doubt nothing is taken out', () {
      final lines = supportFirstText.split('\n');
      String without(int i) => ([...lines]..removeAt(i)).join('\n');
      String changed(int i, String line) => ([...lines]..[i] = line).join('\n');
      for (final text in [
        'I lost my phone',
        '',
        for (var i = 0; i < 7; i++) without(i),
        // Another order, words before it, two languages.
        [lines[1], lines[0], ...lines.skip(2)].join('\n'),
        'Hello\n$supportFirstText',
        changed(2, 'Från: Sergels torg 1'),
        // The rider wrote on the app's own lines.
        changed(1, 'Date and time: not then, it was an hour later'),
        changed(4, 'Price: 3,00 kr but I paid 300'),
        changed(5, 'Payment: Apple Pay, and I was asked for cash too'),
        changed(0, 'Ride type: Movera. The car was not what I booked'),
        changed(6, 'more about the payment'),
        changed(3, 'To:'),
      ]) {
        expect(SupportRideDetails.read(text), isNull, reason: text);
      }
    });

    test('a changed place is in doubt when the app knows the ride', () {
      SupportTicketView ticket(String text) => SupportTicketView.fromJson({
        'ticketId': 'tkt_1',
        'tripId': 'trp_1',
        'subject': 'Lost item',
        'messages': [
          {'from': 'rider', 'text': text},
        ],
      });
      final known = supportRide('trp_1');
      final text = supportFirstText.replaceFirst('torg 1,', 'torg 1 (gate),');
      final doubt = supportFirstMessage(ticket(text), known);
      expect(doubt.first, text);
      expect(doubt.ride!.from, 'Sergels torg 1, 111 57 Stockholm');
      // Not known: the changed words stand in the card, none is lost.
      final card = supportFirstMessage(ticket(text), null);
      expect(card.first, 'I lost my phone');
      expect(card.ride!.from, contains('(gate)'));
      expect(
        supportFirstMessage(ticket(supportFirstText), known).first,
        'I lost my phone',
      );
    });

    test('the subject: topic and ride, any other one whole', () {
      expect(supportSubject('Lost item · Movera · Mon, 21 Dec · 21:38'), (
        title: 'Lost item',
        below: 'Movera · Mon, 21 Dec · 21:38',
      ));
      // "Today" was the day it was written.
      expect(supportSubject('Payment · Movera · Today, 21 Dec · 21:38'), (
        title: 'Payment',
        below: 'Movera · 21 Dec · 21:38',
      ));
      for (final other in [
        'Lost item',
        'My bag · black · on the back seat',
        'The app stops when I open it',
        '',
      ]) {
        expect(supportSubject(other), (title: other, below: null));
      }
    });
  });

  group('the list of tickets', () {
    testWidgets('picture, topic, last words, day and dot; heard as a button', (
      tester,
    ) async {
      final heard = tester.ensureSemantics();
      await pump(tester, const SupportMessages());
      expect(find.text('Open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      server
        ..unread = true
        ..more = {
          ...server.more,
          'lastMessageAt': '2025-12-21T21:52:00',
          'lastMessage': {
            'from': 'support',
            'text': 'We found it.',
            'supportName': 'Muhammad',
          },
        };
      await pump(tester, const SupportMessages());
      expect(find.text('Lost item'), findsOneWidget);
      // chat-2-7: with new words the dot, not the status.
      expect(find.text('Open'), findsNothing);
      expect(find.text('Muhammad: We found it.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SupportPicture),
          matching: find.text('M'),
        ),
        findsOneWidget,
      );
      final said = tester.getSemantics(_key('support-ticket-tkt_1'));
      expect(said.flagsCollection.isButton, isTrue);
      for (final part in [
        'Lost item',
        '21 Dec 2025',
        'We found it.',
        'Unread',
      ]) {
        expect(said.label, contains(part));
      }
      heard.dispose();
    });

    testWidgets('a long subject stands whole, 320 wide and large', (
      tester,
    ) async {
      final long = 'The app stops when I open the map · again ' * 3;
      server.more = {'subject': long, 'category': 'help'};
      for (final text in [1.0, 2.0]) {
        await pump(
          tester,
          const SupportMessages(),
          size: const Size(320, 568),
          text: text,
        );
        expect(tester.takeException(), isNull);
        final words = tester.widget<RichText>(
          find.descendant(
            of: find.textContaining('The app stops'),
            matching: find.byType(RichText),
          ),
        );
        expect(words.maxLines, isNull);
        expect(words.text.toPlainText().length, greaterThan(100));
      }
    });
  });

  group('a conversation', () {
    testWidgets('the ride once, in the card; own words in the bubble', (
      tester,
    ) async {
      server
        ..write(supportFirstText)
        ..say('tkt_1', 'We are asking the driver.')
        ..write(supportFirstText);
      await thread(tester);
      final card = find.byType(SupportRideCard);
      for (final words in [
        // Owner 2026-12-25 23:42: all details stay on the ride card.
        'Lost item',
        'Mon, 21 Dec · 21:38',
        'Sergels torg 1, 111 57 Stockholm',
        'Odenplan 2, 113 22 Stockholm',
        '3,00 kr · Apple Pay',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(words)),
          findsOneWidget,
          reason: words,
        );
      }
      expect(find.text('I lost my phone'), findsOneWidget);
      // Only the first message carries the ride.
      expect(find.text(supportFirstText), findsOneWidget);
      // In the top bar; the time alone is under the bubble.
      expect(find.text('Movera Support'), findsOneWidget);
    });

    testWidgets('clock and battery are dark on the light top', (tester) async {
      await thread(tester);
      final style = SystemChrome.latestStyle!;
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
    });

    testWidgets('no ride: subject and status, the message whole', (
      tester,
    ) async {
      server
        ..more = {'subject': 'The map is empty', 'category': 'help'}
        ..write('The map is empty\nsince today');
      await thread(tester);
      expect(find.text('The map is empty'), findsOneWidget);
      expect(find.text('The map is empty\nsince today'), findsOneWidget);
    });

    testWidgets('no message box when support closed it quietly', (
      tester,
    ) async {
      server.write(supportFirstText);
      await thread(tester);
      await tester.enterText(_key('support-ticket-reply'), 'half a sen');
      server.status = 'resolved';
      // No push: the page finds out by itself.
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(_key('support-ticket-reply'), findsNothing);
      expect(_key('support-ticket-closed'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('half a sen'), findsOneWidget);
      expect(_key('support-ticket-new'), findsOneWidget);
      // Support can open it again: still read every 20 seconds.
      final reads = server.requests.length;
      await tester.pump(const Duration(seconds: 21));
      expect(server.requests.length, reads + 1);
    });

    for (final (reason, status) in [
      ('ticket_closed', 'Closed'),
      ('ticket_solved', 'Closed'),
    ]) {
      testWidgets('$reason while he sends: the words stay', (tester) async {
        await thread(tester);
        server.onPost = (_) async {
          server.status = reason == 'ticket_closed' ? 'closed' : 'resolved';
          return SupportServer.refuse(409, 'invalid_transition', reason);
        };
        await tester.enterText(_key('support-ticket-reply'), 'One more');
        await tap(tester, 'support-ticket-reply-send');
        expect(_key('support-ticket-reply'), findsNothing);
        expect(find.text(status), findsOneWidget);
        expect(find.text('One more'), findsOneWidget);
        await tester.ensureVisible(_key('support-ticket-new'));
        await tap(tester, 'support-ticket-new');
        expect(
          tester
              .widget<TextField>(_key('support-message-field'))
              .controller!
              .text,
          'One more',
        );
      });
    }

    testWidgets('the page is left: it reads no more', (tester) async {
      await thread(tester);
      final reads = server.requests.length;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
      expect(server.requests.length, reads);
    });

    testWidgets('320 wide with large text and the keyboard', (tester) async {
      server
        ..write(supportFirstText)
        ..say('tkt_1', 'We are asking the driver. ' * 6);
      for (final status in ['open', 'resolved']) {
        server.status = status;
        tester.view.viewInsets = const FakeViewPadding(bottom: 216);
        await pump(
          tester,
          SupportTicketThread(
            key: ValueKey(status),
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(),
          ),
          size: const Size(320, 568),
          text: 2,
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('the ride first', () {
    Widget help([List<SupportRide>? rides]) => Scaffold(
      body: SingleChildScrollView(
        child: SupportTopicLines(
          cards: true,
          loadRides: () async => rides ?? pictureRides(),
        ),
      ),
    );

    for (final topic in ['ride_dispute', 'lost_item', 'payment', 'safety']) {
      testWidgets('$topic: the ride goes along to support', (tester) async {
        await pump(tester, help());
        await tap(tester, 'support-topic-$topic');
        expect(find.text('Select a ride'), findsOneWidget);
        await tap(tester, 'support-ride-ondemand-trp_1');
        expect(find.byType(SupportRideCard), findsOneWidget);
        expect(find.text('Odenplan 2, 113 22 Stockholm'), findsOneWidget);
        expect(find.text('259,00 kr · Apple Pay'), findsOneWidget);
        await tester.enterText(_key('support-message-field'), 'My words');
        await tester.pump();
        await tap(tester, 'support-message-send');
        final sent = server.bodyOf(server.posts.single);
        expect(sent['tripId'], 'trp_1');
        expect(sent['category'], topic);
        expect(sent['subject'], endsWith('· Movera · Mon, 21 Dec · 21:38'));
        final read = SupportRideDetails.read(sent['text'] as String)!;
        expect(read.words, 'My words');
        expect(read.ride.to, 'Odenplan 2, 113 22 Stockholm');
        expect(find.byType(SupportTicketThread), findsOneWidget);
        // Back goes to the topics, not to a second choice of a ride.
        await tester.tap(find.byType(RiderBackMark));
        await tester.pumpAndSettle();
        expect(find.text('Select a ride'), findsNothing);
        expect(_key('support-topic-$topic'), findsOneWidget);
      });
    }

    testWidgets('app, account and other write at once', (tester) async {
      for (final topic in ['help', 'account']) {
        await pump(tester, KeyedSubtree(key: UniqueKey(), child: help()));
        await tap(tester, 'support-topic-$topic');
        expect(find.text('Select a ride'), findsNothing);
        expect(_key('support-message-field'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a ride that is chosen is not asked for again', (tester) async {
      await pump(tester, SelectIssue(ride: supportRide('trp_1')));
      await tester.ensureVisible(_key('support-topic-safety'));
      await tap(tester, 'support-topic-safety');
      expect(find.text('Select a ride'), findsNothing);
      expect(find.byType(SupportRideCard), findsOneWidget);
    });

    testWidgets('a blocked rider writes without the list of rides', (
      tester,
    ) async {
      await pump(
        tester,
        const Scaffold(
          body: SingleChildScrollView(child: SupportTopicLines(all: true)),
        ),
      );
      await tap(tester, 'support-topic-safety');
      expect(_key('support-message-field'), findsOneWidget);
    });

    testWidgets('no rides: he can still write', (tester) async {
      await pump(tester, help(const []));
      await tap(tester, 'support-topic-lost_item');
      await tap(tester, 'support-without-ride');
      await tester.enterText(_key('support-message-field'), 'My bag');
      await tester.pump();
      await tap(tester, 'support-message-send');
      final sent = server.bodyOf(server.posts.single);
      expect(sent.containsKey('tripId'), isFalse);
      expect(sent['text'], 'My bag');
    });

    testWidgets('rides that cannot be read: again, or without', (tester) async {
      var works = false;
      await pump(
        tester,
        SelectSupportRide(
          topic: 'payment',
          readRides: (_) async =>
              works ? (rides: pictureRides(), next: null) : throw 'offline',
        ),
      );
      expect(find.text(L10n.current.historyLoadFailed), findsOneWidget);
      expect(_key('support-without-ride'), findsOneWidget);
      works = true;
      await tap(tester, 'support-rides-retry');
      expect(_key('support-ride-ondemand-trp_1'), findsOneWidget);
      expect(_key('support-without-ride'), findsNothing);
    });

    testWidgets('rides that never answer: he can write after 8 seconds', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(String topic) => MaterialApp(
        home: SelectSupportRide(
          key: ValueKey(topic),
          topic: topic,
          readRides: (_) => Future.delayed(
            const Duration(minutes: 5),
            () => (rides: const <SupportRide>[], next: null),
          ),
        ),
      );
      await tester.pumpWidget(page('payment'));
      await tester.pump(const Duration(seconds: 9));
      expect(_key('support-without-ride'), findsOneWidget);
      // Safety never waits.
      await tester.pumpWidget(page('safety'));
      await tester.pump();
      expect(_key('support-without-ride'), findsOneWidget);
      await tester.pump(const Duration(minutes: 6));
    });

    testWidgets('a ride the server does not know: sent without its id', (
      tester,
    ) async {
      server.onPost = (request) async =>
          server.bodyOf(request).containsKey('tripId')
          ? SupportServer.refuse(404, 'not_found', 'trip_not_found')
          : null;
      await pump(
        tester,
        SupportChat(ride: supportRide('trp_1'), topic: 'safety'),
      );
      await tester.enterText(_key('support-message-field'), 'Help');
      await tester.pump();
      await tap(tester, 'support-message-send');
      expect(server.posts, hasLength(2));
      expect(
        server.bodyOf(server.posts.last)['text'],
        contains('To: Odenplan 2'),
      );
      expect(find.byType(SupportTicketThread), findsOneWidget);
    });
  });

  group('select a ride', () {
    Future<void> open(WidgetTester tester, {SupportRidesReader? read}) => pump(
      tester,
      SelectSupportRide(
        topic: 'lost_item',
        today: DateTime(2026, 12, 25),
        readRides: read,
        loadRides: read == null ? () async => pictureRides() : null,
      ),
    );
    Future<void> day(WidgetTester tester, int day) =>
        tap(tester, 'days-calendar-2026-12-$day');
    List<String> shown(WidgetTester tester) => [
      for (final id in ['trp_1', 'trp_2', 'trp_3', 'trp_4'])
        if (_key('support-ride-ondemand-$id').evaluate().isNotEmpty) id,
    ];

    testWidgets('finished, cancelled, a day, a period, both together', (
      tester,
    ) async {
      final heard = tester.ensureSemantics();
      await open(tester);
      expect(shown(tester), ['trp_1', 'trp_2', 'trp_3', 'trp_4']);
      await tap(tester, 'support-filter-finished');
      expect(shown(tester), ['trp_1', 'trp_3', 'trp_4']);
      await tap(tester, 'support-filter-cancelled');
      expect(shown(tester), ['trp_2']);
      await tap(tester, 'support-filter-all');

      await tap(tester, 'support-filter-date');
      expect(find.text('Select date'), findsOneWidget);
      await day(tester, 18);
      await day(tester, 21);
      expect(find.text('18 – 21 Dec 2026'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('18 – 21 Dec'), findsOneWidget);
      expect(shown(tester), ['trp_1', 'trp_2', 'trp_3']);
      await tap(tester, 'support-filter-finished');
      expect(shown(tester), ['trp_1', 'trp_3']);

      // One day.
      await tap(tester, 'support-filter-date');
      await day(tester, 18);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('18 Dec'), findsOneWidget);
      expect(shown(tester), ['trp_3']);

      // Nothing that day.
      await tap(tester, 'support-filter-cancelled');
      expect(find.text(L10n.current.supportFilterEmpty), findsOneWidget);
      expect(_key('support-without-ride'), findsOneWidget);
      expect(
        find.bySemanticsLabel(L10n.current.supportClearDate),
        findsOneWidget,
      );
      await tap(tester, 'support-filter-date-clear');
      expect(find.text('Date'), findsOneWidget);
      expect(shown(tester), ['trp_2']);
      heard.dispose();
    });

    testWidgets('cancel keeps the days; days after today cannot be chosen', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, 'support-filter-date');
      await day(tester, 26);
      await day(tester, 31);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Date'), findsOneWidget);
      await tap(tester, 'support-filter-date');
      await day(tester, 25);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Date'), findsOneWidget);
    });

    testWidgets('older rides are read on, page by page', (tester) async {
      final asked = <String?>[];
      Future<SupportRidesPage> read(String? cursor) async {
        asked.add(cursor);
        final page = int.parse(cursor ?? '0');
        return (
          rides: [
            for (var i = 0; i < 10; i++)
              supportRide(
                'p$page-$i',
                at: DateTime(2026, 12 - page, 20 - i, 9),
                cancelled: page == 3 && i == 0,
              ),
          ],
          next: page == 5 ? null : '${page + 1}',
        );
      }

      await open(tester, read: read);
      expect(asked, [null]);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(asked.length, greaterThan(1));
      await tester.drag(find.byType(ListView), const Offset(0, 9000));
      await tester.pumpAndSettle();
      // The only cancelled ride stands on the fourth page.
      await tap(tester, 'support-filter-cancelled');
      expect(_key('support-ride-ondemand-p3-0'), findsOneWidget);
      expect(asked, [null, '1', '2', '3', '4', '5']);
    });

    testWidgets('for some days it stops when older pages cannot fit', (
      tester,
    ) async {
      final asked = <String?>[];
      await open(
        tester,
        read: (cursor) async {
          asked.add(cursor);
          final page = int.parse(cursor ?? '0');
          return (
            rides: [
              supportRide('p$page', at: DateTime(2026, 12 - page, 20, 9)),
            ],
            next: '${page + 1}',
          );
        },
      );
      // One ride a page fills no screen: it reads until it is full.
      final first = asked.length;
      expect(first, lessThan(12));
      await tap(tester, 'support-filter-date');
      await day(tester, 20);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(asked.length, first);
      expect(_key('support-ride-ondemand-p0'), findsOneWidget);
    });

    testWidgets('320 wide and large text in every language', (tester) async {
      for (final code in L10n.codes) {
        L10n.use(code);
        for (final text in [1.0, 2.0]) {
          await pump(
            tester,
            SelectSupportRide(
              key: ValueKey('$code $text'),
              topic: 'safety',
              today: DateTime(2026, 12, 25),
              loadRides: () async => pictureRides(),
            ),
            size: const Size(320, 568),
            text: text,
          );
          await tap(tester, 'support-filter-date');
          await day(tester, 18);
          expect(tester.takeException(), isNull, reason: '$code $text');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });
}
