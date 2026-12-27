import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_marks.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_blocked_server.dart';
import 'job19_support_server.dart';

/// Plan job 19, F2 step 2 (owner "Yes, he can do that"): a blocked rider
/// writes to support inside the app, and nothing else. Against the stand-in.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // A3-4: the support pages load on first open (lib/app/deferred_screens.dart);
    // a deferred load does not finish inside a widget test's fake clock.
    await loadDeferredScreens();
  });
  late BlockedServer server;

  final contact = find.byKey(const ValueKey('account-status-support'));
  final field = find.byKey(const ValueKey('support-message-field'));
  final send = find.byKey(const ValueKey('support-message-send'));
  Finder topic(String code) => find.byKey(ValueKey('support-topic-$code'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideRestoreCoordinator.instance.authRootShowing = false;
    server = BlockedServer()..install();
    RiderModeration.current.value = RiderModeration.fromJson(
      BlockedServer.moderation,
    );
    addTearDown(() {
      SupportTicketRepository.debugApi = null;
      SupportDraft.clear();
      RiderModeration.current.value = RiderModeration.none;
    });
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => ModerationGate(child: child!),
          home: const Scaffold(body: Text('HOME')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openTopic(WidgetTester tester, String code) async {
    await tester.ensureVisible(topic(code));
    await tester.pumpAndSettle();
    await tester.tap(topic(code));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String words) async {
    await tester.enterText(field, words);
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
  }

  testWidgets('picks a topic, writes, and sees the ticket in the list', (
    tester,
  ) async {
    var sent = false;
    server.onPost = (_) async {
      sent = true;
      server.status = 'pending';
      return null;
    };
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(find.text(L10n.current.swTicketStatusOpen), findsOneWidget);
    for (final code in supportTopics) {
      expect(topic(code), findsOneWidget, reason: code);
    }
    await openTopic(tester, 'account');
    await write(tester, 'Why am I paused?');
    expect(sent, isTrue);
    expect(find.byType(SupportTicketThread), findsOneWidget);
    final body = server.bodyOf(server.posts.single);
    expect(body['category'], 'account');
    expect(body['text'], 'Why am I paused?');
    expect(body.containsKey('tripId'), isFalse);
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
    expect(find.byType(SupportTicketThread), findsNothing);
    expect(topic('account'), findsOneWidget);
    expect(server.refused, isEmpty);
  });

  testWidgets('no way from there to rides or the rest of the app', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    final l = L10n.current;
    expect(find.text(l.supportHelpWithRide), findsNothing);
    expect(find.text(l.supportChooseRide), findsNothing);
    await openTopic(tester, 'other');
    expect(find.text(l.supportChooseRide), findsNothing);
    expect(field, findsOneWidget);
    expect(server.refused, isEmpty);
  });

  testWidgets('answers on a ticket, and a closed one leads to a new one', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('support-ticket-tkt_1')));
    await tester.pumpAndSettle();
    server.onPost = (_) async {
      server.status = 'closed';
      return SupportServer.refuse(409, 'invalid_transition', 'ticket_closed');
    };
    await tester.enterText(
      find.byKey(const ValueKey('support-ticket-reply')),
      'One more thing',
    );
    await tester.tap(find.byKey(const ValueKey('support-ticket-reply-send')));
    await tester.pumpAndSettle();
    server.onPost = null;
    await tester.tap(find.byKey(const ValueKey('support-ticket-new')));
    await tester.pumpAndSettle();
    expect(find.text('One more thing'), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.byType(SupportTicketThread), findsOneWidget);
    expect(server.refused, isEmpty);
  });

  testWidgets('a push from support opens the ticket above the blocked screen', (
    tester,
  ) async {
    server.say('tkt_1', 'Here is why.');
    await pump(tester);
    unawaited(openSupportTicketFromNotification('tkt_1'));
    await tester.pumpAndSettle();
    expect(find.text('Here is why.').hitTestable(), findsOneWidget);
    // The same push again: read again, not opened twice.
    server.say('tkt_1', 'And more.');
    unawaited(openSupportTicketFromNotification('tkt_1'));
    await tester.pumpAndSettle();
    expect(find.text('And more.').hitTestable(), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(contact.hitTestable(), findsOneWidget);
  });

  testWidgets('the X of the chat goes to the blocked screen, no further', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    await openTopic(tester, 'account');
    await write(tester, 'Why am I paused?');
    expect(find.byType(SupportTicketThread), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('support-chat-close')));
    await tester.pumpAndSettle();
    expect(contact.hitTestable(), findsOneWidget);
    expect(find.text('HOME').hitTestable(), findsNothing);
  });

  testWidgets('the block changes while writing: the words stay', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    await openTopic(tester, 'account');
    await tester.enterText(field, 'half a sen');
    RiderModeration.current.value = RiderModeration.fromJson({
      ...BlockedServer.moderation,
      'level': 'banned',
      'reason': 'Unpaid fees',
    });
    await tester.pumpAndSettle();
    expect(find.text('half a sen').hitTestable(), findsOneWidget);
    await tester.tap(find.byType(RiderBackMark));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Unpaid fees'), findsOneWidget);
  });

  group('the limits: said as not sent, the words stay', () {
    testWidgets('three open tickets: a later try is a new one', (tester) async {
      server.onPost = (_) async =>
          SupportServer.refuse(409, 'conflict', 'support_ticket_limit');
      await pump(tester);
      await tester.tap(contact);
      await tester.pumpAndSettle();
      await openTopic(tester, 'account');
      await write(tester, 'Why?');
      expect(
        find.byKey(const ValueKey('support-message-error')),
        findsOneWidget,
      );
      expect(find.text('Why?'), findsOneWidget);
      server.onPost = null;
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.byType(SupportTicketThread), findsOneWidget);
      expect(server.keys.toSet(), hasLength(2));
    });

    testWidgets('twenty messages a day', (tester) async {
      server.onPost = (_) async => http.Response(
        jsonEncode({
          'code': 'rate_limited',
          'message': 'x',
          'reason': 'support_message_limit',
        }),
        429,
        headers: {'retry-after': '3600'},
      );
      await pump(tester);
      await tester.tap(contact);
      await tester.pumpAndSettle();
      await openTopic(tester, 'account');
      await write(tester, 'Why?');
      expect(server.posts, hasLength(1), reason: 'not tried by itself');
      expect(
        find.byKey(const ValueKey('support-message-error')),
        findsOneWidget,
      );
      expect(find.text('Why?'), findsOneWidget);
    });
  });
}
