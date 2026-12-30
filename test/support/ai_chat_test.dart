import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_dispute_repository.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support_screens_server.dart';

/// Contract 0.18.323 `supportDesk.aiFirst`: an AI answers first, a person
/// after (owner 2026-12-25). What the rider sees at each `aiState`.
const _ai = 'Orbit'; // owner 2026-12-29, choice a
const _answer = 'You changed the address. The price went from 75 kr to 93 kr.';
const _solved = 'Is your problem solved?';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  void state(String? value) => server.more = {
    'subject': 'Price or payment · Movera · Mon, 21 Dec · 21:38',
    'category': 'payment',
    'aiState': ?value,
  };

  void says(String text, {String auto = 'ai', String? name = _ai}) =>
      server.auto('tkt_1', auto, text, name: name);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    server.write(supportFirstText);
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
    addTearDown(() => L10n.use('en'));
  });

  /// Not pumpAndSettle: the dots move as long as the AI writes.
  Future<void> wait(WidgetTester tester, [int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    Widget? page,
    Size size = const Size(402, 874),
    double text = 1,
    bool still = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        key: UniqueKey(),
        builder: (_, _) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: child!,
          ),
          home:
              page ??
              SupportTicketThread(
                ticketId: 'tkt_1',
                repository: SupportTicketRepository(),
              ),
        ),
      ),
    );
    await wait(tester);
  }

  final yes = _key('support-answer-yes');
  final no = _key('support-answer-no');
  final robot = _key('support-robot');
  final dots = _key('support-typing');
  Finder bubble(String words) => find.widgetWithText(SupportBubble, words);
  List<http.Request> answers() => [
    for (final r in server.posts)
      if (r.url.path.endsWith('/solved')) r,
  ];
  int reads() => server.requests.where((r) => r.method == 'GET').length;

  /// The chat of the first step: no AI anywhere.
  void ordinary() {
    expect(find.text('Movera Support'), findsOneWidget);
    expect(find.text('AI support agent'), findsNothing);
    expect(find.text('is writing…'), findsNothing);
    expect(find.text(_ai), findsNothing);
    expect(robot, findsNothing);
    expect(dots, findsNothing);
    expect(yes, findsNothing);
    expect(no, findsNothing);
    expect(_key('support-ticket-reply'), findsOneWidget);
  }

  group('what each state shows', () {
    testWidgets('thinking: its name, "is writing…", the robot and the dots', (
      tester,
    ) async {
      state('thinking');
      await pump(tester);
      expect(find.text(_ai), findsOneWidget);
      expect(find.text('is writing…'), findsOneWidget);
      expect(find.text('AI support agent'), findsNothing);
      expect(dots, findsOneWidget);
      // At the top and beside the dots.
      expect(robot, findsNWidgets(2));
      expect(yes, findsNothing);
      expect(_key('support-ticket-reply'), findsOneWidget);
    });

    testWidgets('talking: it asked something; no Yes and No', (tester) async {
      says('Which price did you see?');
      state('talking');
      await pump(tester);
      expect(find.text(_ai), findsOneWidget);
      expect(find.text('AI support agent'), findsOneWidget);
      expect(robot, findsOneWidget);
      expect(dots, findsNothing);
      expect(yes, findsNothing);
      expect(no, findsNothing);
      expect(bubble('Which price did you see?'), findsOneWidget);
    });

    testWidgets('asked: the question is a bubble of its own, then Yes and No', (
      tester,
    ) async {
      says('$_answer\n\n$_solved');
      state('asked');
      await pump(tester);
      expect(bubble(_answer), findsOneWidget);
      expect(bubble(_solved), findsOneWidget);
      expect(yes, findsOneWidget);
      expect(no, findsOneWidget);
      expect(
        tester.getTopLeft(yes).dy,
        greaterThan(tester.getBottomLeft(bubble(_solved)).dy - 1),
      );
      // One time for the two.
      expect(
        find.descendant(
          of: find.byType(SupportBubble),
          matching: find.byType(SupportTimeLine),
        ),
        findsNWidgets(2),
      );
      expect(dots, findsNothing);
    });

    for (final (name, value) in [
      ('no state', null),
      ('a state this app does not know', 'dreaming'),
      ('handed', 'handed'),
    ]) {
      testWidgets('$name: the chat of the first step', (tester) async {
        says('$_answer\n\n$_solved');
        state(value);
        await pump(tester);
        ordinary();
        // What it said before stays.
        expect(bubble(_answer), findsOneWidget);
      });
    }

    testWidgets('closed: no buttons and no dots, the stars', (tester) async {
      says('$_answer\n\n$_solved');
      for (final value in ['solved', 'asked', 'thinking']) {
        state(value);
        server.status = 'resolved';
        await pump(tester);
        expect(yes, findsNothing);
        expect(dots, findsNothing);
        expect(_key('support-ticket-reply'), findsNothing);
        expect(find.text('How was our support?'), findsOneWidget);
      }
    });

    testWidgets('danger: the number, the answer and the question, each alone', (
      tester,
    ) async {
      says('Call 112 now\nGet help.\n\n$_answer\n\nTalk to an agent?');
      state('offered');
      await pump(tester);
      expect(bubble('Call 112 now\nGet help.'), findsOneWidget);
      expect(bubble(_answer), findsOneWidget);
      expect(bubble('Talk to an agent?'), findsOneWidget);
      expect(yes, findsOneWidget);
    });

    testWidgets('the emergency line is nobody\'s: shown, without a name', (
      tester,
    ) async {
      const call = 'Call 112 now\nIf someone is hurt, call.';
      says(call, auto: 'emergency', name: null);
      state(null);
      await pump(tester);
      ordinary();
      expect(bubble(call), findsOneWidget);
    });
  });

  group('Yes and No', () {
    for (final (value, field) in [('asked', 'solved'), ('offered', 'person')]) {
      for (final (button, chosen) in [(yes, true), (no, false)]) {
        testWidgets('$value, $chosen: { $field: $chosen }, once', (
          tester,
        ) async {
          says('$_answer\n\n$_solved');
          state(value);
          await pump(tester);
          final gate = Completer<void>();
          server.onPost = (request) async {
            await gate.future;
            server.messages['tkt_1']!.add({
              'messageId': 'mine',
              'from': 'rider',
              'text': chosen ? 'Yes' : 'No',
              'at': '2026-12-22T10:00:00Z',
            });
            says('I understand.', auto: 'ai_handed');
            state('handed');
            return http.Response(jsonEncode(server.ticket('tkt_1')), 200);
          };
          await tester.tap(button);
          await tester.tap(button);
          await tester.pump();
          // And the other one while it is on its way.
          await tester.tap(chosen ? no : yes, warnIfMissed: false);
          await tester.pump();
          expect(answers(), hasLength(1));
          expect(
            answers().single.url.path,
            '/api/v1/support/tickets/tkt_1/solved',
          );
          expect(server.bodyOf(answers().single), {field: chosen});
          expect(answers().single.headers['Idempotency-Key'], isNotEmpty);
          gate.complete();
          await wait(tester);
          // His choice is the server's message: said once.
          expect(bubble(chosen ? 'Yes' : 'No'), findsOneWidget);
          expect(bubble('I understand.'), findsOneWidget);
          expect(yes, findsNothing);
          expect(find.text('Movera Support'), findsOneWidget);
          expect(find.text(_ai), findsNothing);
        });
      }
    }

    testWidgets('not sent: the buttons stay, the same key goes again', (
      tester,
    ) async {
      says('$_answer\n\n$_solved');
      state('asked');
      await pump(tester);
      server.onPost = (_) async => http.Response('{}', 503);
      await tester.tap(no);
      await wait(tester);
      expect(yes, findsOneWidget);
      expect(no, findsOneWidget);
      expect(find.text('The message was not sent. Try again.'), findsOneWidget);
      final first = answers().length;
      await tester.tap(no);
      await wait(tester);
      expect(answers().length, greaterThan(first));
      expect({
        for (final r in answers()) r.headers['Idempotency-Key'],
      }, hasLength(1));
    });

    testWidgets('the question is not open any more: the chat is read again', (
      tester,
    ) async {
      says('$_answer\n\n$_solved');
      state('asked');
      await pump(tester);
      server.onPost = (_) async {
        state('handed');
        return refused(409, 'invalid_transition', 'ticket_not_asked');
      };
      await tester.tap(yes);
      await wait(tester);
      ordinary();
      expect(find.text('The message was not sent. Try again.'), findsNothing);
    });

    testWidgets(
      'not open any more, and not read: his next press is a new one',
      (tester) async {
        says('$_answer\n\n$_solved');
        state('asked');
        await pump(tester);
        server
          ..readsFail = true
          ..onPost = (_) async =>
              refused(409, 'invalid_transition', 'ticket_not_asked');
        await tester.tap(yes);
        await wait(tester);
        expect(yes, findsOneWidget);
        expect(
          find.text('The message was not sent. Try again.'),
          findsOneWidget,
        );
        await tester.tap(yes);
        await wait(tester);
        expect({
          for (final r in answers()) r.headers['Idempotency-Key'],
        }, hasLength(2));
      },
    );

    testWidgets('another 409: the words "not sent", the buttons stay', (
      tester,
    ) async {
      says('$_answer\n\n$_solved');
      state('asked');
      await pump(tester);
      server.onPost = (_) async => refused(409, 'conflict', 'something_else');
      await tester.tap(yes);
      await wait(tester);
      expect(yes, findsOneWidget);
      expect(find.text('The message was not sent. Try again.'), findsOneWidget);
    });

    testWidgets('he writes instead: an ordinary message', (tester) async {
      says('$_answer\n\n$_solved');
      state('asked');
      await pump(tester);
      await tester.enterText(_key('support-ticket-reply'), 'But why?');
      await tester.pump();
      server.onPost = (_) async {
        server.write('But why?');
        state('thinking');
        return http.Response(jsonEncode(server.ticket('tkt_1')), 200);
      };
      await tester.tap(_key('support-ticket-reply-send'));
      await wait(tester);
      expect(answers(), isEmpty);
      expect(server.posts.single.url.path, endsWith('/messages'));
      expect(yes, findsNothing);
      expect(dots, findsOneWidget);
    });
  });

  testWidgets('while it writes the chat is read every 3 seconds, else 20', (
    tester,
  ) async {
    state('thinking');
    await pump(tester);
    final before = reads();
    await wait(tester, 6200);
    expect(reads() - before, inInclusiveRange(2, 3));
    says('Which price did you see?');
    state('talking');
    await wait(tester, 3200);
    expect(bubble('Which price did you see?'), findsOneWidget);
    expect(dots, findsNothing);
    final after = reads();
    await wait(tester, 15000);
    expect(reads(), after);
    await wait(tester, 6000);
    expect(reads(), after + 1);
  });

  testWidgets('a closed chat is read every 20 seconds, whatever its state', (
    tester,
  ) async {
    state('thinking');
    server.status = 'closed';
    await pump(tester);
    final before = reads();
    await wait(tester, 10000);
    expect(reads(), before);
  });

  testWidgets('a message sent while it waited 20 s: 3 s at once', (
    tester,
  ) async {
    says('Which price did you see?');
    state('talking');
    await pump(tester);
    await tester.enterText(_key('support-ticket-reply'), '75');
    await tester.pump();
    server.onPost = (_) async {
      server.write('75');
      state('thinking');
      return http.Response(jsonEncode(server.ticket('tkt_1')), 200);
    };
    await tester.tap(_key('support-ticket-reply-send'));
    await wait(tester, 300);
    final sent = reads();
    await wait(tester, 3200);
    expect(reads(), sent + 1);
  });

  testWidgets('a person joins: the whole AI talk stays above that line', (
    tester,
  ) async {
    says('Which price did you see?');
    server.write('75');
    says('$_answer\n\n$_solved');
    server.write('No');
    says('I am passing you to an agent.', auto: 'ai_handed');
    says(
      'Muhammad has joined the conversation',
      auto: 'support_joined',
      name: 'Muhammad',
    );
    server.say('tkt_1', 'Hi, I am Muhammad.');
    state('handed');
    // Opened now, and opened again.
    for (var i = 0; i < 2; i++) {
      await pump(tester, size: const Size(402, 1600));
      final order = [
        'I lost my phone',
        'Which price did you see?',
        '75',
        _answer,
        _solved,
        'No',
        'I am passing you to an agent.',
        'Muhammad has joined the conversation',
        'Hi, I am Muhammad.',
      ];
      final tops = [
        for (final words in order) tester.getTopLeft(find.text(words)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('Muhammad'), findsOneWidget);
      expect(find.text(_ai), findsNothing);
      expect(robot, findsNothing);
    }
  });

  testWidgets('no text of the app offers a person', (tester) async {
    for (final value in ['thinking', 'talking']) {
      state(value);
      await pump(tester);
      for (final words in [
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
      ].nonNulls) {
        expect(
          words.toLowerCase(),
          isNot(matches(RegExp('talk to|person|human|soon'))),
        );
      }
    }
  });

  group('the list', () {
    Future<String?> last(WidgetTester tester, String text, String auto) async {
      server.more = {
        ...server.more,
        'lastMessageAt': '2026-12-22T10:00:00Z',
        'lastMessage': {
          'messageId': 'm9',
          'from': 'support',
          'text': text,
          'at': '2026-12-22T10:00:00Z',
          'auto': auto,
          if (auto != 'emergency') 'supportName': _ai,
        },
      };
      await pump(tester, page: const SupportMessages());
      return tester.widget<Text>(_key('support-ticket-last-tkt_1')).data;
    }

    testWidgets('the robot, its name and the open question', (tester) async {
      state('asked');
      expect(
        await last(tester, '$_answer\n\n$_solved', 'ai'),
        '$_ai: $_solved',
      );
      expect(robot, findsOneWidget);
    });

    testWidgets('solved with his Yes: still the robot', (tester) async {
      state('solved');
      server
        ..status = 'resolved'
        ..more = {
          ...server.more,
          'lastMessage': {'from': 'rider', 'text': 'Yes'},
        };
      await pump(tester, page: const SupportMessages());
      expect(robot, findsOneWidget);
    });

    testWidgets('the emergency line is Movera\'s', (tester) async {
      state(null);
      expect(
        await last(tester, 'Call 112 now', 'emergency'),
        'Movera Support: Call 112 now',
      );
      expect(robot, findsNothing);
    });
  });

  group('the start (aiFirst.beforeWriting)', () {
    const welcome = 'Hi, welcome to Movera support.\nWhat is it about?';
    const hello = 'Hi, I am Orbit. What is it about?';
    const yesIt = {'answersFirst': true, 'name': _ai};

    void topics(Object? hint, {Future<void>? after}) {
      final body = jsonEncode({
        'country': 'SE',
        'topics': supportTopics,
        'supportAi': ?hint,
      });
      server.onTopics = () async {
        await after;
        return http.Response(body, 200);
      };
    }

    void withAi() {
      expect(find.text(_ai), findsOneWidget);
      expect(find.text('AI support agent'), findsOneWidget);
      expect(robot, findsOneWidget);
    }

    testWidgets('present, Get help with this ride: its look and words', (
      tester,
    ) async {
      topics(yesIt);
      await pump(tester, page: RideHelpScreen(ride: supportTrip('trp_1')));
      await wait(tester, 2500);
      withAi();
      expect(bubble(hello), findsOneWidget);
      await tester.tap(_key('ride-help-choice-payment'));
      await wait(tester, 4000);
      expect(
        bubble('Thank you. Tell me what happened and I will help you.'),
        findsOneWidget,
      );
      // Read once, as before.
      expect(
        server.requests.where((r) => r.url.path.endsWith('/topics')),
        hasLength(1),
      );
    });

    testWidgets('present, a topic tapped on Support, and the receipt', (
      tester,
    ) async {
      topics(yesIt);
      for (final page in [const SupportChat(topic: 'help'), receipt(server)]) {
        await pump(tester, page: page);
        await wait(tester, 4000);
        withAi();
        expect(bubble(hello), findsOneWidget);
      }
    });

    for (final (name, hint) in <(String, Object?)>[
      ('absent', null),
      ('false', {'answersFirst': false, 'name': _ai}),
      ('no name', {'answersFirst': true}),
      ('an empty name', {'answersFirst': true, 'name': '  '}),
      ('a name that is a number', {'answersFirst': true, 'name': 7}),
      ('"true" as a word', {'answersFirst': 'true', 'name': _ai}),
      ('a word', 'yes'),
      ('a list', [yesIt]),
    ]) {
      testWidgets('$name: the start of the first step', (tester) async {
        topics(hint);
        for (final page in [
          RideHelpScreen(ride: supportTrip('trp_1')),
          const SupportChat(topic: 'help'),
        ]) {
          await pump(tester, page: page);
          await wait(tester, 2500);
          ordinaryStart(robot, dots);
          expect(bubble(welcome), findsOneWidget);
        }
      });
    }

    testWidgets('the topics cannot be read: the start of the first step', (
      tester,
    ) async {
      server.readsFail = true;
      await pump(tester, page: const SupportChat(topic: 'help'));
      await wait(tester, 5000);
      expect(tester.takeException(), isNull);
      ordinaryStart(robot, dots);
      expect(_key('support-message-field'), findsOneWidget);
    });

    testWidgets('it comes late: words he has read do not change', (
      tester,
    ) async {
      final gate = Completer<void>();
      topics(yesIt, after: gate.future);
      await pump(tester, page: RideHelpScreen(ride: supportTrip('trp_1')));
      expect(bubble(welcome), findsOneWidget);
      gate.complete();
      await wait(tester);
      withAi();
      expect(bubble(welcome), findsOneWidget);
      expect(bubble(hello), findsNothing);
    });

    testWidgets('yes, but the ticket has no aiState: an ordinary chat', (
      tester,
    ) async {
      topics(yesIt);
      await pump(tester, page: RideHelpScreen(ride: supportTrip('trp_1')));
      await wait(tester, 2500);
      await tester.tap(_key('ride-help-choice-payment'));
      await wait(tester, 4000);
      final card = tester.getSize(_key('ride-help-ride'));
      server.onPost = (_) async {
        state(null);
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
      await tester.enterText(_key('ride-help-message'), 'It was too high');
      await tester.pump();
      await tester.tap(_key('ride-help-send'));
      await wait(tester, 4000);
      expect(find.byType(SupportTicketThread), findsOneWidget);
      ordinary();
      expect(tester.takeException(), isNull);
      // All he saw is there still, and no word says why.
      expect(bubble(hello), findsOneWidget);
      expect(_key('ride-help-chosen'), findsOneWidget);
      expect(tester.getSize(_key('ride-help-ride')), card);
      expect(find.byType(SupportErrorLine), findsNothing);
    });
  });

  group('from the first message', () {
    void first(String? value) {
      server.onPost = (_) async {
        state(value);
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
    }

    Future<void> send(WidgetTester tester) async {
      await tester.enterText(_key('ride-help-message'), 'It was too high');
      await tester.pump();
      await tester.tap(_key('ride-help-send'));
      await wait(tester, 4000);
    }

    for (final (name, value) in [('on', 'thinking'), ('off', null)]) {
      testWidgets('Get help with this ride, $name', (tester) async {
        await pump(tester, page: RideHelpScreen(ride: supportTrip('trp_1')));
        ordinaryStart(robot, dots);
        await wait(tester, 2500);
        await tester.tap(_key('ride-help-choice-payment'));
        await wait(tester, 4000);
        first(value);
        await send(tester);
        expect(find.byType(SupportTicketThread), findsOneWidget);
        if (value == null) {
          ordinary();
        } else {
          expect(find.text(_ai), findsOneWidget);
          expect(dots, findsOneWidget);
          // The page went on: nothing he saw is gone.
          expect(_key('ride-help-chosen'), findsOneWidget);
        }
      });
    }

    testWidgets('Report an issue on the receipt', (tester) async {
      await pump(tester, page: receipt(server));
      await wait(tester, 5000);
      first('thinking');
      await tester.enterText(_key('receipt-dispute-detail'), 'Too high');
      await tester.pump();
      await tester.tap(_key('receipt-dispute-submit'));
      await wait(tester, 4000);
      expect(find.text(_ai), findsOneWidget);
      expect(find.text('is writing…'), findsOneWidget);
      expect(dots, findsOneWidget);
    });
  });

  for (final (code, agent, writing, y, n) in [
    ('en', 'AI support agent', 'is writing…', 'Yes', 'No'),
    ('sv', 'AI-supportagent', 'skriver…', 'Ja', 'Nej'),
    ('fr', 'Agent d’assistance IA', 'écrit…', 'Oui', 'Non'),
  ]) {
    testWidgets('$code: the words, also 320 wide and with large letters', (
      tester,
    ) async {
      L10n.use(code);
      for (final (size, text) in [
        (const Size(402, 874), 1.0),
        (const Size(320, 568), 1.0),
        (const Size(320, 568), 3.12),
      ]) {
        state('thinking');
        await pump(tester, size: size, text: text);
        expect(tester.takeException(), isNull);
        expect(find.text(writing), findsOneWidget);
        server.messages['tkt_1'] = [];
        server.write(supportFirstText);
        says('$_answer\n\n$_solved');
        state('asked');
        await pump(tester, size: size, text: text);
        expect(tester.takeException(), isNull);
        expect(find.text(agent), findsOneWidget);
        expect(
          find.descendant(of: yes, matching: find.text(y)),
          findsOneWidget,
        );
        expect(find.descendant(of: no, matching: find.text(n)), findsOneWidget);
        expect(tester.getSize(yes).height, greaterThanOrEqualTo(44));
        expect(tester.getSize(no).width, greaterThanOrEqualTo(44));
      }
    });
  }

  testWidgets('less motion: nothing moves while it writes', (tester) async {
    state('thinking');
    await pump(tester, still: true);
    expect(dots, findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a screen reader hears that it writes, and the answer', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    state('thinking');
    await pump(tester);
    expect(find.bySemanticsLabel('$_ai is writing…'), findsOneWidget);
    says('Which price did you see?');
    state('talking');
    await wait(tester, 4000);
    expect(
      tester.getSemantics(find.text('Which price did you see?')),
      matchesSemantics(
        label: 'Which price did you see?\n10:00',
        isLiveRegion: true,
      ),
    );
    handle.dispose();
  });
}

/// The start knows nothing of the AI: the server says it with the answer.
void ordinaryStart(Finder robot, Finder dots) {
  expect(find.text('Movera Support'), findsOneWidget);
  expect(robot, findsNothing);
  expect(find.text('AI support agent'), findsNothing);
}

Widget receipt(RideTicketServer server) => SupportChat.receipt(
  ride: supportRide('trp_1'),
  receipt: const SupportRideDetails(
    type: 'Movera',
    when: 'Mon, 21 Dec · 21:38',
    from: 'Odenplan',
    to: 'Slussen',
    price: '122 kr',
    payment: 'Cash',
  ),
  send: RideCompleteController(
    disputes: RideDisputeRepository(api: server.api),
  ).submitDispute,
);

http.Response refused(int code, String error, String reason) => http.Response(
  jsonEncode({'code': error, 'message': reason, 'reason': reason}),
  code,
);
