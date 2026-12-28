import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_support_server.dart';

class _Push implements PushService {
  final foreground = StreamController<PushPayload>.broadcast();
  final opened = StreamController<PushPayload>.broadcast();

  @override
  Stream<PushPayload> get foregroundMessages => foreground.stream;
  @override
  Stream<PushPayload> get openedMessages => opened.stream;
  @override
  Future<PushPayload?> takeInitialMessage() async => null;
  @override
  Future<void> register() async {}
  @override
  Future<void> unregister() async {}
}

PushPayload _reply(String ticketId) => PushPayload.fromMap({
  'kind': 'support_reply',
  'title': 'Reply from Movera Support',
  'deepLink': 'movera://support/$ticketId',
});

/// Plan job 19: N6 (part), N7 and N8 on the rider's ticket pages.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late SupportServer server;
  late _Push push;

  final reply = find.byKey(const ValueKey('support-ticket-reply'));
  final send = find.byKey(const ValueKey('support-ticket-reply-send'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideRestoreCoordinator.instance.authRootShowing = false;
    server = SupportServer()..install();
    addTearDown(() => SupportTicketRepository.debugApi = null);
    push = _Push();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    // Started in the test's own clock, or its pushes never arrive.
    final coordinator = PushCoordinator(
      push: push,
      openRide: (_) async => false,
      openSupport: openSupportTicketFromNotification,
      openNotifications: () => fail('the ticket opens'),
      notifications: NotificationsController(store: NotificationsRepository()),
    );
    await coordinator.start();
    addTearDown(coordinator.stop);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget thread() => SupportTicketThread(
    ticketId: 'tkt_1',
    repository: SupportTicketRepository(),
  );

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  group('N6: the ticket is read again', () {
    testWidgets('on a push, with the half-written answer and the keyboard '
        'kept', (tester) async {
      await pump(tester, thread());
      await tester.tap(reply);
      await tester.enterText(reply, 'half a sen');
      await tester.pumpAndSettle();
      server.say('tkt_1', 'We found it.');
      push.foreground.add(_reply('tkt_1'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('We found it.'), findsOneWidget);
      expect(find.text('half a sen'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('on coming back to the app', (tester) async {
      await pump(tester, thread());
      server.say('tkt_1', 'We found it.');
      await comeBack(tester);
      expect(find.text('We found it.'), findsOneWidget);
    });

    testWidgets('a failed read keeps what is shown', (tester) async {
      server.say('tkt_1', 'We found it.');
      await pump(tester, thread());
      server.readsFail = true;
      await comeBack(tester);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('We found it.'), findsOneWidget);
      expect(find.text(L10n.current.supportTicketsFailed), findsNothing);
    });

    testWidgets('the list: on a push, on return from a ticket and to the app', (
      tester,
    ) async {
      final l = L10n.current;
      await pump(tester, const SupportMessages());
      expect(find.text(l.swTicketStatusOpen), findsOneWidget);
      server.status = 'pending';
      push.foreground.add(_reply('tkt_1'));
      await tester.pumpAndSettle();
      expect(find.text(l.swTicketStatusOpen), findsNothing);

      await tester.tap(find.byKey(const ValueKey('support-ticket-tkt_1')));
      await tester.pumpAndSettle();
      server.status = 'open';
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(l.swTicketStatusOpen), findsOneWidget);

      server.status = 'pending';
      await comeBack(tester);
      expect(find.text(l.swTicketStatusOpen), findsNothing);
    });
  });

  group('N7: a second push', () {
    testWidgets('for another ticket opens that one', (tester) async {
      server
        ..say('tkt_1', 'Answer one')
        ..say('tkt_2', 'Answer two');
      await pump(tester, const Text('HOME'));
      push.opened.add(_reply('tkt_1'));
      await tester.pumpAndSettle();
      expect(find.text('Answer one'), findsOneWidget);
      push.opened.add(_reply('tkt_2'));
      await tester.pumpAndSettle();
      expect(find.text('Answer two'), findsOneWidget);
    });

    testWidgets('for the open ticket reads it again, one page', (tester) async {
      await pump(tester, const Text('HOME'));
      push.opened.add(_reply('tkt_1'));
      await tester.pumpAndSettle();
      server.say('tkt_1', 'One more thing');
      push.opened.add(_reply('tkt_1'));
      await tester.pumpAndSettle();
      expect(find.text('One more thing'), findsOneWidget);
      moveraNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('for the ticket opened from the list: no second page', (
      tester,
    ) async {
      await pump(tester, const SupportMessages());
      await tester.tap(find.byKey(const ValueKey('support-ticket-tkt_1')));
      await tester.pumpAndSettle();
      push.opened.add(_reply('tkt_1'));
      await tester.pumpAndSettle();
      expect(
        find.byType(SupportTicketThread, skipOffstage: false),
        findsOneWidget,
      );
    });
  });

  group('N8: the ticket was closed while the rider wrote', () {
    for (final (reason, status) in [
      ('ticket_closed', 'closed'),
      ('ticket_solved', 'resolved'),
    ]) {
      testWidgets('$reason: the closed text, and the words go along', (
        tester,
      ) async {
        await pump(tester, thread());
        await tester.enterText(reply, 'It was a blue umbrella');
        server
          ..status = status
          ..onPost = (_) async =>
              SupportServer.refuse(409, 'invalid_transition', reason);
        await tester.tap(send);
        await tester.pumpAndSettle();
        final l = L10n.current;
        expect(
          find.text(l.supportTicketClosedNote.replaceFirst('. ', '.\n')),
          findsOneWidget,
        );
        expect(find.text(l.supportReplyFailed), findsNothing);
        expect(find.text('It was a blue umbrella'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('support-ticket-new')));
        await tester.pumpAndSettle();
        expect(find.byType(SupportChat), findsOneWidget);
        expect(find.text('It was a blue umbrella'), findsOneWidget);
      });
    }

    testWidgets('also when the ticket cannot be read again', (tester) async {
      await pump(tester, thread());
      await tester.enterText(reply, 'It was a blue umbrella');
      server
        ..readsFail = true
        ..onPost = (_) async =>
            SupportServer.refuse(409, 'invalid_transition', 'ticket_closed');
      await tester.tap(send);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(
        find.text(
          L10n.current.supportTicketClosedNote.replaceFirst('. ', '.\n'),
        ),
        findsOneWidget,
      );
      expect(find.text('It was a blue umbrella'), findsOneWidget);
    });
  });
}
