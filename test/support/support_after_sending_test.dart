import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_marks.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';
import 'support_screens_server.dart';

/// Owner 2026-12-25: "Which need select ride then after send it open
/// conversation", and the points of the second check of the same day.
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    // The server's answer to a new ticket: the ticket with its message.
    server.onPost = (request) async {
      if (!request.url.path.endsWith('/tickets')) return null;
      final sent = server.bodyOf(request);
      server.more = {
        'subject': sent['subject'],
        'category': sent['category'],
        'tripId': sent['tripId'],
      };
      server.write(sent['text'] as String);
      return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
    };
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
    addTearDown(() => RiderModeration.current.value = RiderModeration.none);
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: home)),
    );
    await tester.pumpAndSettle();
  }

  Widget help({List<SupportRide>? rides}) => Scaffold(
    body: SingleChildScrollView(
      child: Column(
        children: [
          const Text('HELP'),
          SupportTopicLines(
            cards: true,
            loadRides: () async => rides ?? pictureRides(),
          ),
        ],
      ),
    ),
  );

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
  }

  Future<void> send(WidgetTester tester, String words) async {
    await tester.enterText(_key('support-message-field'), words);
    await tester.pump();
    await tap(tester, 'support-message-send');
  }

  final thread = find.byType(SupportTicketThread);

  group('after sending the conversation opens; back goes to Help', () {
    testWidgets('a topic with a ride', (tester) async {
      await pump(tester, help());
      await tap(tester, 'support-topic-lost_item');
      await tap(tester, 'support-ride-ondemand-trp_1');
      await send(tester, 'I lost my phone');
      expect(server.posts, hasLength(1));
      expect(thread, findsOneWidget);
      expect(find.byType(SupportRideCard), findsOneWidget);
      expect(find.text('259,00 kr · Apple Pay'), findsOneWidget);
      expect(find.text('Odenplan 2, 113 22 Stockholm'), findsOneWidget);
      expect(find.text('I lost my phone'), findsOneWidget);
      await back(tester);
      expect(thread, findsNothing);
      expect(find.byType(SelectSupportRide), findsNothing);
      expect(find.byType(SupportChat), findsNothing);
      expect(find.text('HELP').hitTestable(), findsOneWidget);
    });

    testWidgets('a topic without a ride', (tester) async {
      await pump(tester, help());
      await tap(tester, 'support-topic-help');
      await send(tester, 'The map is empty');
      expect(thread, findsOneWidget);
      await back(tester);
      expect(find.text('HELP').hitTestable(), findsOneWidget);
    });

    testWidgets("a ride's own issue", (tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SelectSupportRide(loadRides: () async => pictureRides()),
              ),
            ),
            child: const Text('HELP'),
          ),
        ),
      );
      await tester.tap(find.text('HELP'));
      await tester.pumpAndSettle();
      await tap(tester, 'support-ride-ondemand-trp_1');
      await tester.tap(find.text('I was charged twice'));
      await tester.pumpAndSettle();
      // The pages on the way are marked: they go when it is sent.
      for (final page in [SelectIssue, SupportChat]) {
        final route = ModalRoute.of(
          tester.element(find.byType(page, skipOffstage: false)),
        );
        expect(route!.settings.arguments, supportStep.arguments);
      }
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                settings: supportStep,
                builder: (_) => SupportChat(
                  ride: supportRide('trp_1'),
                  issue: 'I was charged twice',
                  send: RideDisputeRepository(api: server.api).submit,
                ),
              ),
            ),
      );
      await tester.pumpAndSettle();
      await send(tester, 'See my bank');
      expect(server.posts, hasLength(1));
      expect(thread, findsOneWidget);
      // What he picked and what he wrote are two messages here.
      expect(
        find.widgetWithText(SupportChoicePill, 'I was charged twice'),
        findsOneWidget,
      );
      expect(find.widgetWithText(SupportBubble, 'See my bank'), findsOneWidget);
      expect(
        server.bodyOf(server.posts.single)['text'],
        'I was charged twice\nSee my bank',
      );
      await back(tester);
      expect(find.byType(SelectIssue), findsNothing);
      expect(find.byType(SupportChat), findsNothing);
      // The page he began on (here opened by the test, so not marked).
      expect(find.byType(SelectSupportRide), findsOneWidget);
    });

    testWidgets('Get help with this ride', (tester) async {
      await pump(
        tester,
        RideHelpScreen(ride: supportTrip('trp_1'), initialChoice: 'payment'),
      );
      await tester.enterText(_key('ride-help-message'), 'Too much');
      await tester.pump();
      await tap(tester, 'ride-help-send');
      expect(thread, findsOneWidget);
      expect(find.byType(SupportRideCard), findsOneWidget);
    });

    testWidgets('it cannot be read again: his words, no error, one ticket', (
      tester,
    ) async {
      await pump(tester, help());
      await tap(tester, 'support-topic-safety');
      await tap(tester, 'support-ride-ondemand-trp_1');
      server.guard = (request) => request.url.path.endsWith('/tickets/tkt_1')
          ? http.Response('{}', 503)
          : null;
      await send(tester, 'My words');
      expect(thread, findsOneWidget);
      expect(find.text('My words'), findsOneWidget);
      expect(find.byType(SupportRideCard), findsOneWidget);
      expect(_key('support-ticket-error'), findsNothing);
      expect(server.posts, hasLength(1));
    });

    testWidgets('an answer without messages: his words are shown', (
      tester,
    ) async {
      server.onPost = (request) async {
        server.more = {'subject': 'Safety', 'category': 'safety'};
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
      server.guard = (request) => request.url.path.endsWith('/tickets/tkt_1')
          ? http.Response('{}', 503)
          : null;
      await pump(tester, const SupportChat(topic: 'safety'));
      await send(tester, 'My words');
      expect(find.text('My words'), findsOneWidget);
    });

    testWidgets('two quick touches send once', (tester) async {
      await pump(tester, const SupportChat(topic: 'help'));
      await tester.enterText(_key('support-message-field'), 'Hi');
      await tester.pump();
      await tester.tap(_key('support-message-send'));
      await tester.tap(_key('support-message-send'));
      await tester.pumpAndSettle();
      expect(server.posts, hasLength(1));
      expect(thread, findsOneWidget);
    });

    testWidgets('sent again within a minute: the server gives the first one', (
      tester,
    ) async {
      server
        ..write('My bag')
        ..say('tkt_1', 'We look for it.')
        ..onPost = null;
      await pump(tester, const SupportChat(topic: 'help'));
      await send(tester, 'My bag');
      expect(find.text('My bag'), findsOneWidget);
      expect(find.text('We look for it.'), findsOneWidget);
    });
  });

  testWidgets('a closed topic keeps the words and the ride', (tester) async {
    final open = server.onPost!;
    server.onPost = (request) async =>
        server.bodyOf(request)['category'] == 'payment'
        ? SupportServer.refuse(400, 'invalid_request', 'topic_off')
        : open(request);
    await pump(tester, help());
    await tap(tester, 'support-topic-payment');
    await tap(tester, 'support-ride-ondemand-trp_1');
    await send(tester, 'Charged twice');
    expect(find.text('Charged twice'), findsOneWidget);
    expect(find.byType(SupportRideCard), findsOneWidget);
    await back(tester);
    expect(find.text('HELP').hitTestable(), findsOneWidget);
    await tap(tester, 'support-topic-ride_dispute');
    // The ride is chosen already.
    expect(find.byType(SelectSupportRide), findsNothing);
    expect(find.byType(SupportRideCard), findsOneWidget);
    expect(find.text('Charged twice'), findsOneWidget);
    await tap(tester, 'support-message-send');
    final sent = server.bodyOf(server.posts.last);
    expect(sent['tripId'], 'trp_1');
    expect(sent['text'], endsWith('Charged twice'));
    // Only once: the next message starts with the choice of a ride.
    await back(tester);
    await tap(tester, 'support-topic-ride_dispute');
    expect(find.byType(SelectSupportRide), findsOneWidget);
  });

  group('the ride of a closed topic', () {
    Future<void> closedPayment(WidgetTester tester) async {
      final open = server.onPost!;
      server.onPost = (request) async =>
          server.bodyOf(request)['category'] == 'payment'
          ? SupportServer.refuse(400, 'invalid_request', 'topic_off')
          : open(request);
      await pump(tester, help());
      await tap(tester, 'support-topic-payment');
      await tap(tester, 'support-ride-ondemand-trp_1');
      await send(tester, 'Charged twice');
      await back(tester);
    }

    testWidgets('is never taken for Safety: he chooses; the words go along', (
      tester,
    ) async {
      await closedPayment(tester);
      await tap(tester, 'support-topic-safety');
      expect(find.byType(SelectSupportRide), findsOneWidget);
      await tap(tester, 'support-ride-ondemand-trp_1');
      expect(find.text('Charged twice'), findsOneWidget);
      await back(tester);
      await back(tester);
      // It is gone with that, for every topic.
      await tap(tester, 'support-topic-ride_dispute');
      expect(find.byType(SelectSupportRide), findsOneWidget);
    });

    test('goes with its words: taken together, never the ride alone', () {
      SupportDraft.keep('Charged twice', ride: pictureRides().first);
      expect(SupportDraft.take(), 'Charged twice');
      expect(SupportDraft.takeRide(), isNull);
    });
  });

  testWidgets("a long message is sent whole; the ride's lines give way", (
    tester,
  ) async {
    await pump(tester, help());
    await tap(tester, 'support-topic-lost_item');
    await tap(tester, 'support-ride-ondemand-trp_1');
    final words = 'a' * 5000;
    await send(tester, words);
    final sent = server.bodyOf(server.posts.single);
    expect(sent['text'], words);
    // The ticket still names the ride.
    expect(sent['tripId'], 'trp_1');
    expect(sent['subject'], startsWith('Lost item · '));
  });

  group('a blocked rider', () {
    const refused = 'account_suspended';

    for (final topic in ['ride_dispute', 'lost_item', 'payment', 'safety']) {
      testWidgets('$topic: the rides are refused, he writes without', (
        tester,
      ) async {
        await pump(
          tester,
          SelectSupportRide(
            topic: topic,
            readRides: (_) async => throw refused,
          ),
        );
        await tap(tester, 'support-without-ride');
        await send(tester, 'Why am I blocked?');
        final sent = server.bodyOf(server.posts.single);
        expect(sent['category'], topic);
        expect(sent.containsKey('tripId'), isFalse);
        expect(thread, findsOneWidget);
      });

      testWidgets('$topic from his own messages page', (tester) async {
        RiderModeration.current.value = RiderModeration.fromJson({
          'level': 'banned',
        });
        await pump(tester, const SupportMessages(canWrite: true));
        await tester.ensureVisible(_key('support-topic-$topic'));
        await tap(tester, 'support-topic-$topic');
        expect(find.byType(SelectSupportRide), findsNothing);
        await send(tester, 'Why?');
        expect(thread, findsOneWidget);
        await back(tester);
        expect(find.byType(SupportMessages), findsOneWidget);
      });
    }

    testWidgets('the ride card of his conversation survives', (tester) async {
      RiderModeration.current.value = RiderModeration.fromJson({
        'level': 'banned',
      });
      server
        ..more = {...server.more, 'tripId': 'trp_9'}
        ..write(supportFirstText);
      await pump(
        tester,
        SupportTicketThread(
          ticketId: 'tkt_1',
          repository: SupportTicketRepository(),
        ),
      );
      expect(find.byType(SupportRideCard), findsOneWidget);
      expect(find.text('3,00 kr · Apple Pay'), findsOneWidget);
      expect(find.text('Odenplan 2, 113 22 Stockholm'), findsOneWidget);
      expect(find.text('I lost my phone'), findsOneWidget);
    });

    test('a refused ride is no ride, never an error', () async {
      final support = SupportController(
        onDemand: () async => throw refused,
        scheduled: () => const [],
      );
      expect(await support.findRide('trp_9'), isNull);
    });
  });

  testWidgets('a ride booked days ahead is found by its own day', (
    tester,
  ) async {
    await pump(
      tester,
      SelectSupportRide(
        topic: 'payment',
        today: DateTime(2026, 12, 25),
        // By the day of booking: the older page holds the later ride.
        readRides: (cursor) async => cursor == null
            ? (
                rides: [
                  for (var d = 15; d > 5; d--)
                    supportRide('now-$d', at: DateTime(2026, 12, d, 9)),
                ],
                next: '1',
              )
            : (
                rides: [supportRide('ahead', at: DateTime(2026, 12, 20, 9))],
                next: null,
              ),
      ),
    );
    await tap(tester, 'support-filter-date');
    await tap(tester, 'days-calendar-2026-12-20');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(_key('support-ride-ondemand-ahead'), findsOneWidget);
  });

  testWidgets('Safety: the small line without a ride, under the list', (
    tester,
  ) async {
    for (final topic in ['safety', 'lost_item']) {
      await pump(
        tester,
        SelectSupportRide(
          key: ValueKey(topic),
          topic: topic,
          loadRides: () async => pictureRides(),
        ),
      );
      expect(
        _key('support-without-ride'),
        topic == 'safety' ? findsOneWidget : findsNothing,
      );
    }
    await pump(
      tester,
      SelectSupportRide(topic: 'safety', loadRides: () async => pictureRides()),
    );
    expect(tester.widget(_key('support-without-ride')), isA<RiderTextLink>());
    expect(
      tester.getSize(_key('support-without-ride')).height,
      greaterThanOrEqualTo(44),
    );
    await tap(tester, 'support-without-ride');
    await send(tester, 'Help me');
    expect(server.bodyOf(server.posts.single).containsKey('tripId'), isFalse);
    expect(thread, findsOneWidget);
  });

  testWidgets('the lost item has its name in the three languages', (
    tester,
  ) async {
    addTearDown(() => L10n.use('en'));
    final names = [
      for (final lang in ['en', 'sv', 'fr'])
        () {
          L10n.use(lang);
          return supportTopicLabel(L10n.current, 'lost_item');
        }(),
    ];
    expect(names, ['Lost item', 'Borttappad sak', 'Objet perdu']);
  });

  testWidgets('after an error the page asks less often', (tester) async {
    server.write('Hi');
    await pump(
      tester,
      SupportTicketThread(
        ticketId: 'tkt_1',
        repository: SupportTicketRepository(),
      ),
    );
    server.readsFail = true;
    final before = server.requests.length;
    await tester.pump(const Duration(seconds: 21));
    expect(server.requests.length, before + 1);
    await tester.pump(const Duration(seconds: 21));
    expect(server.requests.length, before + 1);
    await tester.pump(const Duration(seconds: 21));
    expect(server.requests.length, before + 2);
    // It answers again: back to every 20 seconds.
    server.readsFail = false;
    await tester.pump(const Duration(seconds: 81));
    final again = server.requests.length;
    await tester.pump(const Duration(seconds: 21));
    expect(server.requests.length, again + 1);
  });
}
