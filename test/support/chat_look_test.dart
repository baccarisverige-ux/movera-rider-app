import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/auth/presentation/start_error.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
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

/// The support chat in the look of chat-2 (owner 2026-12-25), the first step:
/// without an automatic helper.
Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // A3-4: the support pages load on first open (lib/app/deferred_screens.dart);
    // a deferred load does not finish inside a widget test's fake clock.
    await loadDeferredScreens();
  });
  late RideTicketServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SupportDraft.clear();
    server = RideTicketServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    addTearDown(SupportDraft.clear);
    addTearDown(() => L10n.use('en'));
  });

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(402, 874),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        key: UniqueKey(),
        builder: (_, _) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          // The page he comes from is not the first one of the app.
          initialRoute: '/ride',
          routes: {
            '/': (_) => const Text('FIRST'),
            '/ride': (context) => TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('CAME FROM'),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CAME FROM'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Widget thread() => SupportTicketThread(
    ticketId: 'tkt_1',
    repository: SupportTicketRepository(),
  );

  final from = find.text('CAME FROM').hitTestable();
  final close = _key('support-chat-close');
  final back = find.byType(RiderBackMark);
  Finder ticksOf(Finder what) =>
      find.descendant(of: what, matching: _key('support-sent-ticks'));
  Finder bubble(String words) => find.widgetWithText(SupportBubble, words);

  group('back is one page back, the X leaves Support', () {
    Future<void> toTheMessage(WidgetTester tester) async {
      await pump(tester, SupportHome(loadRides: () async => pictureRides()));
      await tap(tester, _key('support-topic-help'));
      expect(find.byType(SupportChat), findsOneWidget);
    }

    testWidgets('from a new message', (tester) async {
      await toTheMessage(tester);
      await tap(tester, back);
      expect(find.byType(SupportHome), findsOneWidget);
      await tap(tester, _key('support-topic-help'));
      await tap(tester, close);
      expect(from, findsOneWidget);
      expect(find.byType(SupportHome), findsNothing);
    });

    testWidgets('from the conversation after sending', (tester) async {
      await toTheMessage(tester);
      await tester.enterText(_key('support-message-field'), 'The map is empty');
      await tester.pump();
      await tap(tester, _key('support-message-send'));
      expect(find.byType(SupportTicketThread), findsOneWidget);
      await tap(tester, close);
      expect(from, findsOneWidget);
    });

    testWidgets('from a conversation of the list', (tester) async {
      await pump(tester, const SupportMessages());
      expect(close, findsNothing);
      await tap(tester, _key('support-ticket-tkt_1'));
      await tap(tester, back);
      expect(find.byType(SupportMessages), findsOneWidget);
      await tap(tester, _key('support-ticket-tkt_1'));
      await tap(tester, close);
      expect(from, findsOneWidget);
    });

    testWidgets('from Get help with this ride, and his words are kept', (
      tester,
    ) async {
      Widget page() => RideHelpScreen(ride: supportTrip('trp_1'));
      await pump(tester, page());
      await tap(tester, _key('ride-help-choice-payment'));
      await tester.enterText(_key('ride-help-message'), 'Half a sen');
      await tester.pump();
      await tap(tester, close);
      expect(from, findsOneWidget);
      SupportDraft.forgetMemory();
      await tap(tester, from);
      await tap(tester, _key('ride-help-choice-payment'));
      expect(find.text('Half a sen'), findsOneWidget);
    });
  });

  group('the two ticks', () {
    testWidgets('only on what the server has', (tester) async {
      server.onPost = (request) async {
        final sent = server.bodyOf(request);
        server
          ..more = {'subject': sent['subject'], 'category': sent['category']}
          ..write(sent['text'] as String);
        return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
      };
      await pump(tester, RideHelpScreen(ride: supportTrip('trp_1')));
      await tap(tester, _key('ride-help-choice-payment'));
      expect(_key('ride-help-chosen'), findsOneWidget);
      expect(_key('support-sent-ticks'), findsNothing);
      await tester.enterText(_key('ride-help-message'), 'Too much');
      await tester.pump();
      await tap(tester, _key('ride-help-send'));
      // His choice and his words; Movera's have none.
      expect(_key('support-sent-ticks'), findsNWidgets(2));
      expect(ticksOf(bubble('Too much')), findsOneWidget);
    });

    testWidgets('none on what he picked on the page before', (tester) async {
      await pump(tester, const SupportChat(topic: 'help'));
      expect(_key('support-chosen'), findsOneWidget);
      expect(_key('support-message-field'), findsOneWidget);
      expect(_key('support-sent-ticks'), findsNothing);
    });

    testWidgets('never on a message that was not sent; it goes once', (
      tester,
    ) async {
      server.write('First');
      await pump(tester, thread());
      final normal = server.onPost;
      server.onPost = (_) async => http.Response('{}', 500);
      await tester.enterText(_key('support-ticket-reply'), 'Second');
      await tester.pump();
      await tester.tap(_key('support-ticket-reply-send'));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text(L10n.current.supportReplyFailed), findsOneWidget);
      expect(bubble('Second'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      expect(_key('support-sent-ticks'), findsOneWidget);
      server.onPost =
          normal ??
          (request) async {
            server.write(server.bodyOf(request)['text'] as String);
            return http.Response(jsonEncode(server.ticket('tkt_1')), 201);
          };
      await tap(tester, _key('support-ticket-reply-send'));
      expect(find.text(L10n.current.supportReplyFailed), findsNothing);
      expect(bubble('Second'), findsOneWidget);
      expect(ticksOf(bubble('Second')), findsOneWidget);
      expect(server.keys.toSet(), hasLength(1));
    });
  });

  testWidgets('a date over each day; one time under words of one minute', (
    tester,
  ) async {
    void add(String text, DateTime at, {String name = 'Anna'}) =>
        (server.messages['tkt_1'] ??= []).add({
          'messageId': 'm$text',
          'from': 'support',
          'text': text,
          'at': at.toUtc().toIso8601String(),
          'supportName': name,
        });
    add('one', DateTime(2025, 12, 20, 9, 5));
    add('two', DateTime(2025, 12, 20, 9, 5, 40));
    add('three', DateTime(2025, 12, 20, 9, 6));
    add('four', DateTime(2025, 12, 21, 9, 6));
    await pump(tester, thread());
    expect(find.text('Saturday 20 December 2025'), findsOneWidget);
    expect(find.text('Sunday 21 December 2025'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    expect(find.text('09:06'), findsNWidgets(2));
    double under(String above, String below) =>
        tester.getTopLeft(find.text(below)).dy -
        tester.getBottomLeft(find.text(above)).dy;
    expect(under('one', 'two'), lessThan(under('two', 'three')));
  });

  testWidgets('closed: the pill, no field; read again it is the same', (
    tester,
  ) async {
    server
      ..write('My phone')
      ..say('tkt_1', 'We found it.')
      ..status = 'resolved';
    await pump(tester, thread());
    for (var i = 0; i < 2; i++) {
      expect(_key('support-ticket-status'), findsOneWidget);
      expect(find.text('My phone'), findsOneWidget);
      expect(_key('support-ticket-reply'), findsNothing);
      expect(_key('support-ticket-star-5'), findsOneWidget);
      await tap(tester, back);
      await tap(tester, from);
    }
  });

  testWidgets('a push opens the conversation; back and the X go where he was', (
    tester,
  ) async {
    RideRestoreCoordinator.instance.authRootShowing = false;
    server.say('tkt_1', 'We found it.');
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: const Text('CAME FROM'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final way in [back, close]) {
      await openSupportTicketFromNotification('tkt_1');
      await tester.pumpAndSettle();
      expect(find.byType(SupportChatPage), findsOneWidget);
      expect(find.text('We found it.'), findsOneWidget);
      await tap(tester, way);
      expect(from, findsOneWidget);
    }
  });

  testWidgets('from the page of a failed start: the same list, no field', (
    tester,
  ) async {
    await pump(tester, StartError(onRetry: () {}, onSignedOut: () {}));
    await tap(tester, _key('start-support'));
    expect(find.byType(SupportChatPage), findsOneWidget);
    expect(find.text('Support messages'), findsOneWidget);
    expect(_key('support-ticket-tkt_1'), findsOneWidget);
    expect(_key('support-topic-lines'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, back);
    expect(find.byType(StartError), findsOneWidget);
  });

  group('nothing is cut', () {
    const place =
        'Hammarby Sjostad, Lugnets alle 117B, entrance from the water side, '
        '120 66 Stockholm';
    const word = 'Donaudampfschifffahrtsgesellschaftskapitan';

    Future<void> sweep(WidgetTester tester) async {
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 12; i++) {
        await tester.drag(list, const Offset(0, 300), warnIfMissed: false);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final text in tester.renderObjectList<RenderBox>(
        find.descendant(
          of: find.byType(SupportRideCard),
          matching: find.byType(RichText),
        ),
      )) {
        final right = text.localToGlobal(text.size.topRight(Offset.zero)).dx;
        expect(right, lessThanOrEqualTo(320 - 36));
      }
    }

    for (final code in ['en', 'sv', 'fr']) {
      for (final text in [1.0, 1.5, 3.12]) {
        testWidgets('$code, 320 wide, letters $text', (tester) async {
          L10n.use(code);
          const small = Size(320, 568);
          await pump(
            tester,
            RideHelpScreen(ride: supportTrip('trp_1', to: place)),
            size: small,
            text: text,
          );
          await tap(tester, _key('ride-help-choice-other'));
          expect(find.text(place), findsOneWidget);
          await sweep(tester);

          server
            ..more = {'subject': 'My $word is broken', 'category': 'help'}
            ..write('My $word is broken ' * 4)
            ..auto(
              'tkt_1',
              'support_joined',
              'Muhammad has joined the conversation',
              name: 'Muhammad',
            )
            ..say('tkt_1', 'https://example.test/${'a' * 90}');
          for (final status in ['open', 'resolved']) {
            server.status = status;
            await pump(tester, thread(), size: small, text: text);
            expect(find.byType(SupportChatPage), findsOneWidget);
            await sweep(tester);
          }
          await pump(tester, const SupportMessages(), size: small, text: text);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
