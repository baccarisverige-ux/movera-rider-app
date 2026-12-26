import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';
import 'support_screens_server.dart';

/// "Get help with this ride" is a conversation (owner 2026-12-25,
/// get-help-ride-3.mp4: "Okay, approve it").
Finder _key(String key) => find.byKey(ValueKey(key));

const _welcome = 'Hi, welcome to Movera support.\nWhat is it about?';
const _tell = 'Thank you. Tell us what happened and we will help you.';

/// The words are the admin's: the app shows what the server stored.
const _auto = 'We have received your message. An agent will help you soon.';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;
  late bool autoOn;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    autoOn = true;
    server = RideTicketServer()..install();
    server.onPost = (request) async {
      final sent = server.bodyOf(request);
      if (request.url.path.endsWith('/tickets')) {
        server.more = {
          'subject': sent['subject'],
          'category': sent['category'],
          'tripId': sent['tripId'],
        };
        server.write(sent['text'] as String);
        if (autoOn) server.auto('tkt_1', 'person_wrote', _auto);
      } else {
        server.write(sent['text'] as String);
      }
      return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
    };
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
  });

  /// Opens the page; its own story has not begun.
  Future<void> open(
    WidgetTester tester, {
    String? topic,
    bool still = false,
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: child!,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  transitionDuration: Duration.zero,
                  pageBuilder: (_, _, _) => RideHelpScreen(
                    ride: supportTrip('trp_1'),
                    initialChoice: topic,
                  ),
                ),
              ),
              child: const Text('RIDES'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('RIDES'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> after(WidgetTester tester, int milliseconds) async {
    for (var gone = 0; gone < milliseconds; gone += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// How strongly it is seen, 0 when it is not there.
  double seen(WidgetTester tester, Finder what) {
    if (what.evaluate().isEmpty) return 0;
    var all = 1.0;
    for (final e
        in find.ancestor(of: what, matching: find.byType(Opacity)).evaluate()) {
      all *= (e.widget as Opacity).opacity;
    }
    return all;
  }

  final field = _key('ride-help-message');
  final dots = _key('support-typing');
  final thread = find.byType(SupportTicketThread);
  final auto = find.widgetWithText(SupportBubble, _auto);

  Future<void> choose(WidgetTester tester, String code) async {
    await tester.tap(_key('ride-help-choice-$code'));
    await tester.pump();
  }

  Future<void> send(WidgetTester tester, String words) async {
    await tester.enterText(field, words);
    await tester.pump();
    await tester.tap(_key('ride-help-send'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  Color? faceOf(WidgetTester tester, Finder words) {
    final box = tester
        .widgetList<DecoratedBox>(
          find.ancestor(of: words, matching: find.byType(DecoratedBox)),
        )
        .first;
    return (box.decoration as BoxDecoration).color;
  }

  testWidgets('1. the welcome, then the four choices; no write field', (
    tester,
  ) async {
    await open(tester);
    expect(_key('ride-help-ride'), findsOneWidget);
    expect(seen(tester, find.text(_welcome)), 0);
    await after(tester, 1000);
    expect(seen(tester, find.text(_welcome)), 1);
    expect(seen(tester, _key('ride-help-choice-payment')), 0);
    // One after the other.
    await after(tester, 250);
    final first = seen(tester, _key('ride-help-choice-payment'));
    expect(first, greaterThan(0));
    expect(seen(tester, _key('ride-help-choice-other')), lessThan(first));
    await tester.pumpAndSettle();
    for (final code in RideHelpScreen.choiceCodes) {
      expect(seen(tester, _key('ride-help-choice-$code')), 1, reason: code);
    }
    // The car stands in the top bar (chat-2).
    expect(_key('support-picture'), findsOneWidget);
    expect(find.text('Movera Support'), findsOneWidget);
    expect(find.text(L10n.current.rideHelpWhatAbout), findsNothing);
    expect(field, findsNothing);
    expect(_key('ride-help-send'), findsNothing);
  });

  testWidgets(
    '2. his choice goes right and light blue, dots, the second bubble, '
    'then the field',
    (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      final start = tester.getRect(find.text('Lost item'));
      await choose(tester, 'lost_item');
      // It begins where it was touched.
      final chosen = _key('ride-help-chosen');
      final words = find.descendant(
        of: chosen,
        matching: find.text('Lost item'),
      );
      expect(tester.getRect(words).left, closeTo(start.left, 3));
      expect(tester.getRect(words).top, closeTo(start.top, 3));
      await after(tester, 750);
      expect(tester.getRect(chosen).right, closeTo(402 - 16, .5));
      expect(faceOf(tester, words), const Color(0xFFE6F3FF));
      for (final code in RideHelpScreen.choiceCodes) {
        expect(_key('ride-help-choice-$code'), findsNothing, reason: code);
      }
      expect(find.text('Price or payment'), findsNothing);
      await after(tester, 600);
      expect(dots, findsOneWidget);
      expect(seen(tester, find.text(_tell)), 0);
      expect(field, findsNothing);
      await after(tester, 1150);
      expect(dots, findsNothing);
      expect(seen(tester, find.text(_tell)), 1);
      expect(field, findsNothing);
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(874));
      expect(find.text(L10n.current.supportTellWhatHappened), findsOneWidget);
      expect(server.posts, isEmpty);
    },
  );

  for (final code in RideHelpScreen.choiceCodes) {
    testWidgets('2b. $code glides from where it was touched', (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      final words = RideHelpScreen.choiceLabel(L10n.current, code);
      final start = tester.getRect(find.text(words)).left;
      await choose(tester, code);
      final chosen = _key('ride-help-chosen');
      var last = -1.0;
      for (var i = 0; i < 16; i++) {
        final left = tester.getRect(chosen).left + 46 / 3;
        if (i < 3) expect(left, closeTo(start, 12), reason: '$i');
        expect(left, greaterThanOrEqualTo(last - 3), reason: '$i');
        last = left;
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.getRect(chosen).right, closeTo(402 - 16, .5));
    });
  }

  testWidgets("3. his bubble, dots, the server's automatic bubble; the page "
      'goes on', (tester) async {
    // The test letters are wide: high enough for the whole story.
    await open(tester, size: const Size(402, 1100));
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    final between =
        tester.getRect(find.text(_tell)).top -
        tester.getRect(find.text(_welcome)).top;
    final box = tester.getRect(field);
    await send(tester, 'The price is wrong');
    // The same page to the eye: nothing jumps, no other page slides in.
    expect(thread, findsOneWidget);
    expect(find.byType(RideHelpScreen), findsNothing);
    // The older messages go up together, for the new one.
    expect(
      tester.getRect(find.text(_tell)).top -
          tester.getRect(find.text(_welcome)).top,
      closeTo(between, .5),
    );
    final reply = _key('support-ticket-reply');
    // (Its words are shorter now, so it can be a line lower.)
    expect(tester.getRect(reply).bottomLeft, box.bottomLeft);
    expect(tester.getRect(reply).right, box.right);
    expect(find.text('Movera Support'), findsOneWidget);
    await after(tester, 500);
    final mine = find.widgetWithText(SupportBubble, 'The price is wrong');
    expect(seen(tester, mine), 1);
    expect(tester.widget<SupportBubble>(mine).mine, isTrue);
    expect(seen(tester, auto), 0);
    await after(tester, 600);
    expect(dots, findsOneWidget);
    expect(seen(tester, auto), 0);
    await tester.pumpAndSettle();
    expect(dots, findsNothing);
    expect(seen(tester, auto), 1);
    expect(_key('support-picture'), findsOneWidget);
    // As his message, and in the card.
    expect(find.text('Price or payment'), findsNWidgets(2));
    expect(find.text(L10n.current.supportReplyHint), findsOneWidget);
    expect(find.text(L10n.current.rideHelpOpenMessages), findsNothing);
    // A push for this ticket finds it open.
    final route = ModalRoute.of(tester.element(thread))!.settings;
    expect(route.name, AppRoutes.supportTicket);
    expect(route.arguments, 'tkt_1');
  });

  testWidgets('4. the automatic message is off: nothing is made up', (
    tester,
  ) async {
    autoOn = false;
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    await send(tester, 'The price is wrong');
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(dots, findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.text('The price is wrong'), findsOneWidget);
    expect(find.byType(SupportBubble), findsNWidgets(3));
    expect(_key('support-ticket-reply'), findsOneWidget);
  });

  testWidgets('5. not stored: the error, his words, no automatic bubble', (
    tester,
  ) async {
    final normal = server.onPost!;
    server.onPost = (_) async => http.Response('{}', 500);
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(_key('ride-help-error'), findsOneWidget);
    expect(thread, findsNothing);
    expect(auto, findsNothing);
    expect(dots, findsNothing);
    expect(
      tester.widget<TextField>(field).controller!.text,
      'The price is wrong',
    );
    // The choice stands; a new try goes through.
    expect(_key('ride-help-chosen'), findsOneWidget);
    server.onPost = normal;
    await tester.tap(_key('ride-help-send'));
    await tester.pumpAndSettle();
    expect(auto, findsOneWidget);
    expect(server.keys.toSet(), hasLength(1));
  });

  testWidgets('6. he writes again and support answers: a normal conversation', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle();
    final button = _key('support-ticket-reply-send');
    // Grey until there are words, as before the first message.
    final posts = server.posts.length;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(server.posts, hasLength(posts));
    final round = find.ancestor(of: button, matching: find.byType(Material));
    expect(tester.widget<Material>(round.first).color, const Color(0xFFF1F3F6));
    await tester.enterText(_key('support-ticket-reply'), 'It was 93 kr');
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('It was 93 kr'), findsOneWidget);
    expect(server.posts.last.url.path, endsWith('/tkt_1/messages'));
    server.say('tkt_1', 'I look at it now');
    SupportUpdates.ticketAnswered('tkt_1');
    await tester.pumpAndSettle();
    expect(find.text('I look at it now'), findsOneWidget);
    // Never twice, also after it was read again.
    expect(auto, findsOneWidget);
    expect(find.text(_welcome), findsOneWidget);
  });

  testWidgets('7. opened again: what the server has, no more', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          key: UniqueKey(),
          home: SupportTicketThread(
            ticketId: 'tkt_1',
            repository: SupportTicketRepository(api: server.api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_welcome), findsNothing);
    expect(find.text(_tell), findsNothing);
    expect(find.byType(SupportBubble), findsNWidgets(2));
    expect(find.text('The price is wrong'), findsOneWidget);
    expect(auto, findsOneWidget);
  });

  testWidgets('8. from "Lost items": the choice is made already', (
    tester,
  ) async {
    await open(tester, topic: 'lost_item');
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_key('ride-help-choice-payment'), findsNothing);
    }
    expect(seen(tester, _key('ride-help-chosen')), 1);
    expect(find.text('Lost item'), findsNWidgets(2));
    await tester.pumpAndSettle();
    await send(tester, 'My keys');
    await tester.pumpAndSettle();
    expect(server.bodyOf(server.posts.single)['category'], 'lost_item');
  });

  testWidgets('9. reduce motion: the same order, nothing moves', (
    tester,
  ) async {
    await open(tester, still: true);
    var places = <Finder, Rect>{};
    var there = <Finder>{};
    final order = <Finder>[];
    final story = [
      find.text(_welcome),
      _key('ride-help-choice-other'),
      dots,
      find.text(_tell),
      field,
    ];
    void look() {
      for (final part in story) {
        final strength = seen(tester, part);
        if (strength == 0) continue;
        expect(strength, 1, reason: 'no fading: $part');
        if (!order.contains(part)) order.add(part);
      }
      // The older ones make room at once when something new is there, and
      // stand still between.
      final now = {
        for (final part in [...story, _key('ride-help-chosen')])
          if (seen(tester, part) > 0) part: tester.getRect(part),
      };
      if (setEquals(now.keys.toSet(), there)) expect(now, places);
      there = now.keys.toSet();
      places = now;
    }

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      look();
    }
    await choose(tester, 'payment');
    expect(tester.getRect(_key('ride-help-chosen')).right, 402 - 16);
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      look();
    }
    expect(order, story);
  });

  testWidgets('10. the topic was closed: the choices come back, his words '
      'stay', (tester) async {
    final normal = server.onPost!;
    server.onPost = (_) async =>
        SupportServer.refuse(409, 'conflict', 'topic_off');
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle();
    expect(find.text(L10n.current.supportTopicClosed), findsOneWidget);
    expect(_key('ride-help-choice-payment'), findsNothing);
    expect(find.text(_tell), findsNothing);
    expect(
      tester.widget<TextField>(field).controller!.text,
      'The price is wrong',
    );
    server.onPost = normal;
    await choose(tester, 'other');
    await tester.pumpAndSettle();
    await tester.tap(_key('ride-help-send'));
    await tester.pumpAndSettle();
    expect(server.bodyOf(server.posts.last)['category'], 'other');
    expect(find.text('Something else'), findsNWidgets(2));
  });

  testWidgets('10b. from "Lost items", and that topic was closed: the choices '
      'are seen', (tester) async {
    server.onPost = (_) async =>
        SupportServer.refuse(409, 'conflict', 'topic_off');
    await open(tester, topic: 'lost_item');
    await tester.pumpAndSettle();
    await send(tester, 'My keys');
    await tester.pumpAndSettle();
    expect(_key('ride-help-chosen'), findsNothing);
    for (final code in ['payment', 'ride_dispute', 'other']) {
      expect(seen(tester, _key('ride-help-choice-$code')), 1, reason: code);
    }
  });

  testWidgets('11. a screen reader hears each new bubble', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await after(tester, 1400);
    expect(find.bySemanticsLabel(_tell), findsNothing);
    await tester.pumpAndSettle();
    final told = tester.getSemantics(find.text(_tell));
    expect(told, isSemantics(isLiveRegion: true));
    expect(told.label, startsWith(_tell));
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle();
    final stored = tester.getSemantics(find.text(_auto));
    expect(stored, isSemantics(isLiveRegion: true));
    expect(stored.label, startsWith(_auto));
    handle.dispose();
  });

  testWidgets('12. a small phone: each step is brought into view', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, size: const Size(320, 568));
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('ride-help-choice-payment'));
    await tester.pumpAndSettle();
    await choose(tester, 'payment');
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text(_tell)).bottom,
      lessThanOrEqualTo(tester.getRect(field).top),
    );
    await send(tester, 'The price is wrong');
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text(_auto)).bottom,
      lessThanOrEqualTo(tester.getRect(_key('support-ticket-reply')).top),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('13. he leaves in the middle of the story: no error', (
    tester,
  ) async {
    await open(tester);
    await after(tester, 1500);
    await choose(tester, 'payment');
    await after(tester, 1000);
    await tester.tap(find.byTooltip(L10n.current.back));
    await tester.pumpAndSettle();
    expect(find.text('RIDES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
