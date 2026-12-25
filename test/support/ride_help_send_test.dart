import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plan_proofs/job19_support_server.dart';
import 'support_screens_server.dart';

/// "Get help with this ride" (owner 2026-12-25, get-help-ride-1.png) and his
/// question "double check if the message is going through": from the button
/// to the request to the server and back.
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    server.onPost = (request) async {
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
  });

  Future<void> pump(
    WidgetTester tester, {
    Reservation? ride,
    String? topic = 'payment',
    RideHelpSender? send,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RideHelpScreen(
                    ride: ride ?? supportTrip('trp_1'),
                    initialChoice: topic,
                    send: send,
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
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String words) async {
    await tester.enterText(_key('ride-help-message'), words);
    await tester.pump();
  }

  Future<void> press(WidgetTester tester) async {
    await tester.tap(_key('ride-help-send'));
    await tester.pumpAndSettle();
  }

  String words(WidgetTester tester) =>
      tester.widget<TextField>(_key('ride-help-message')).controller!.text;

  final thread = find.byType(SupportTicketThread);

  /// Nothing on the page looks sent, his words are there, an error stands.
  void notSent(WidgetTester tester, String text) {
    expect(thread, findsNothing);
    expect(_key('ride-help-sent'), findsNothing);
    // Only Movera's two bubbles, none of his.
    for (final bubble in tester.widgetList<SupportBubble>(
      find.byType(SupportBubble),
    )) {
      expect(bubble.mine, isFalse);
      expect(bubble.text, isNot(text));
    }
    expect(_key('ride-help-error'), findsOneWidget);
    expect(words(tester), text);
  }

  group('does the message go through', () {
    testWidgets('his words, the trip, the topic and the ride are sent', (
      tester,
    ) async {
      await pump(tester);
      await write(tester, 'The price is wrong');
      await press(tester);
      final post = server.posts.single;
      expect(post.url.path, '/api/v1/support/tickets');
      final body = server.bodyOf(post);
      expect(body['tripId'], 'trp_1');
      expect(body['category'], 'payment');
      expect(
        body['subject'],
        'Price or payment · Movera · Mon, 21 Dec · 21:38',
      );
      expect(
        body['text'],
        'Ride type: Movera\n'
        'Date and time: Mon, 21 Dec · 21:38\n'
        'From: Sergels torg 1, 111 57 Stockholm\n'
        'To: Odenplan 2, 113 22 Stockholm\n'
        'Price: 259,00 kr\n'
        'Payment: Apple Pay\n'
        '\n'
        'The price is wrong',
      );
      // The conversation: the card once and only his words.
      expect(thread, findsOneWidget);
      expect(find.byType(SupportRideCard), findsOneWidget);
      expect(find.text('The price is wrong'), findsOneWidget);
      expect(find.textContaining('Ride type'), findsNothing);
      await tester.tap(find.byTooltip(L10n.current.back));
      await tester.pumpAndSettle();
      expect(find.text('RIDES'), findsOneWidget);
    });

    testWidgets("nothing looks sent before the server's answer", (
      tester,
    ) async {
      final answer = Completer<void>();
      final normal = server.onPost!;
      server.onPost = (request) async {
        await answer.future;
        return normal(request);
      };
      await pump(tester);
      await write(tester, 'The price is wrong');
      await tester.tap(_key('ride-help-send'));
      // A second quick touch sends nothing.
      await tester.tap(_key('ride-help-send'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 3));
      expect(server.posts, hasLength(1));
      expect(thread, findsNothing);
      expect(_key('ride-help-sent'), findsNothing);
      expect(words(tester), 'The price is wrong');
      answer.complete();
      await tester.pumpAndSettle();
      expect(thread, findsOneWidget);
      expect(server.posts, hasLength(1));
    });

    final failures = <String, Future<http.Response?> Function(http.Request)>{
      'no network': (_) => throw http.ClientException('offline'),
      '429': (_) async => SupportServer.refuse(429, 'rate_limited', 'slow'),
      '500': (_) async => http.Response('{}', 500),
      '503': (_) async => http.Response('{}', 503),
    };
    for (final MapEntry(key: name, value: fails) in failures.entries) {
      testWidgets('$name: an error, his words stay, a new try sends', (
        tester,
      ) async {
        final normal = server.onPost!;
        server.onPost = fails;
        await pump(tester);
        await write(tester, 'The price is wrong');
        await press(tester);
        await tester.pumpAndSettle(const Duration(seconds: 5));
        notSent(tester, 'The price is wrong');
        server.onPost = normal;
        await press(tester);
        expect(thread, findsOneWidget);
        // The same key: the server never makes two tickets of it.
        expect(server.keys.toSet(), hasLength(1));
      });
    }

    testWidgets('too many messages today: the server says so', (tester) async {
      server.onPost = (_) async =>
          SupportServer.refuse(429, 'rate_limited', 'support_message_limit');
      await pump(tester);
      await write(tester, 'Hi');
      await press(tester);
      notSent(tester, 'Hi');
      expect(find.text(L10n.current.supportMessageLimit), findsOneWidget);
    });

    testWidgets('a ride the server does not know: sent without its id', (
      tester,
    ) async {
      final normal = server.onPost!;
      server.onPost = (request) async =>
          server.bodyOf(request).containsKey('tripId')
          ? SupportServer.refuse(404, 'not_found', 'trip_not_found')
          : normal(request);
      await pump(tester);
      await write(tester, 'Help');
      await press(tester);
      expect(server.posts, hasLength(2));
      expect(
        server.bodyOf(server.posts.last)['text'],
        contains('From: Sergels torg 1'),
      );
      expect(thread, findsOneWidget);
    });
  });

  testWidgets('the send button is black only with a topic and words', (
    tester,
  ) async {
    Color? look() => tester
        .widget<Material>(
          find
              .ancestor(
                of: _key('ride-help-send'),
                matching: find.byType(Material),
              )
              .first,
        )
        .color;
    await pump(tester, topic: null);
    // No topic, no button (get-help-ride-3.mp4).
    expect(_key('ride-help-send'), findsNothing);
    await tester.tap(_key('ride-help-choice-other'));
    await tester.pumpAndSettle();
    expect(look(), RiderLook.softButton);
    await write(tester, 'Words');
    expect(look(), RiderLook.ink);
    await write(tester, '  ');
    expect(look(), RiderLook.softButton);
  });

  testWidgets('a topic and own words are both needed', (tester) async {
    await pump(tester, topic: null);
    expect(_key('ride-help-send'), findsNothing);
    await tester.tap(_key('ride-help-choice-other'));
    await tester.pumpAndSettle();
    await press(tester);
    await write(tester, '   ');
    await press(tester);
    expect(server.posts, isEmpty);
    await write(tester, 'Words');
    await press(tester);
    expect(server.bodyOf(server.posts.single)['category'], 'other');
  });

  testWidgets('words without a topic are not sent', (tester) async {
    // Kept from the last time; the field comes after the topic.
    await SupportDraft.write(
      SupportDraft.newChat('ride-help', 'trp_1'),
      'Words',
    );
    await pump(tester, topic: null);
    expect(_key('ride-help-message'), findsNothing);
    expect(_key('ride-help-send'), findsNothing);
    expect(server.posts, isEmpty);
    await tester.tap(_key('ride-help-choice-other'));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty);
    expect(words(tester), 'Words');
  });

  testWidgets('a cancelled ride: its fee, on the card and to support', (
    tester,
  ) async {
    await pump(tester, ride: supportTrip('trp_2', price: 0, cancelled: true));
    final price = find.textContaining('0,00 kr · Cancelled');
    expect(price, findsOneWidget);
    await write(tester, 'Why?');
    await press(tester);
    expect(
      server.bodyOf(server.posts.single)['text'],
      contains('Price: 0,00 kr · Cancelled'),
    );
  });

  testWidgets('the words are kept per ride when the page closes', (
    tester,
  ) async {
    await pump(tester);
    await write(tester, 'Half a sentence');
    await tester.tap(find.byTooltip(L10n.current.back));
    await tester.pumpAndSettle();
    // The app was closed too.
    SupportDraft.forgetMemory();
    await tester.tap(find.text('RIDES'));
    await tester.pumpAndSettle();
    expect(words(tester), 'Half a sentence');
    await press(tester);
    expect(thread, findsOneWidget);
    await tester.tap(find.byTooltip(L10n.current.back));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RIDES'));
    await tester.pumpAndSettle();
    expect(words(tester), isEmpty);
  });

  testWidgets('another ride has its own words', (tester) async {
    await SupportDraft.write(SupportDraft.newChat('ride-help', 'trp_9'), 'No');
    await pump(tester);
    expect(words(tester), isEmpty);
  });

  testWidgets('the older way without a ticket: it says that it was sent', (
    tester,
  ) async {
    await pump(
      tester,
      send:
          ({
            tripId,
            required category,
            required subject,
            required text,
          }) async => null,
    );
    await write(tester, 'The price is wrong');
    await press(tester);
    expect(_key('ride-help-sent'), findsOneWidget);
    expect(
      find.widgetWithText(SupportBubble, 'The price is wrong'),
      findsOneWidget,
    );
    expect(find.text('Open support messages'), findsOneWidget);
    expect(_key('ride-help-message'), findsNothing);
  });

  testWidgets('for a screen reader and for the finger', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, topic: null);
    expect(
      tester.getSemantics(_key('ride-help-choice-payment')),
      isSemantics(
        label: 'Price or payment',
        isButton: true,
        hasTapAction: true,
      ),
    );
    for (final code in RideHelpScreen.choiceCodes) {
      final size = tester.getSize(_key('ride-help-choice-$code'));
      expect(size.height, greaterThanOrEqualTo(44), reason: code);
    }
    handle.dispose();
  });

  for (final (width, text) in [(320.0, 1.0), (390.0, 2.0), (320.0, 2.0)]) {
    testWidgets('$width wide, text $text, keyboard open: all can be reached', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, topic: null);
      tester.view.physicalSize = Size(width, 700);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        _key('ride-help-choice-other'),
        60,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(_key('ride-help-choice-other'));
      await tester.pumpAndSettle();
      await tester.tap(_key('ride-help-choice-other'));
      await tester.pumpAndSettle();
      await write(tester, 'One\ntwo\nthree\nfour\nfive');
      expect(tester.takeException(), isNull);
      await press(tester);
      expect(server.bodyOf(server.posts.single)['category'], 'other');
    });
  }
}
