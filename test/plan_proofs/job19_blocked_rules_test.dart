import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_blocked_server.dart';
import 'job19_support_server.dart';

/// Plan job 19, the review's five rules for a blocked rider: the limits have
/// their own text, Android back, no location question, the level is read
/// again, and the server alone decides (no build switch).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late BlockedServer server;

  final contact = find.byKey(const ValueKey('account-status-support'));
  final field = find.byKey(const ValueKey('support-message-field'));
  final send = find.byKey(const ValueKey('support-message-send'));

  void block() => RiderModeration.current.value = RiderModeration.fromJson(
    BlockedServer.moderation,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance;
    server = BlockedServer()..install();
    addTearDown(() {
      SupportTicketRepository.debugApi = null;
      ModerationGate.debugReadLevel = null;
      SupportDraft.clear();
      RiderModeration.current.value = RiderModeration.none;
    });
  });

  Future<void> pump(WidgetTester tester, {Widget? home}) async {
    await tester.pumpWidget(
      ModerationBack(
        child: MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            navigatorKey: moveraNavigatorKey,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => ModerationGate(child: child!),
            home: home ?? const Scaffold(body: Text('HOME')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('limits', () {
    for (final (status, code, reason, text) in [
      (409, 'conflict', 'support_ticket_limit', 'supportTicketLimit'),
      (429, 'rate_limited', 'support_message_limit', 'supportMessageLimit'),
    ]) {
      String said() => text == 'supportTicketLimit'
          ? L10n.current.supportTicketLimit
          : L10n.current.supportMessageLimit;

      testWidgets('$reason on a new ticket', (tester) async {
        server.onPost = (_) async => SupportServer.refuse(status, code, reason);
        await pump(tester, home: const SupportChat(topic: 'account'));
        await tester.enterText(field, 'Why?');
        await tester.pump();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text(said()), findsOneWidget);
        expect(find.text(L10n.current.supportSendFailed), findsNothing);
        expect(find.text('Why?'), findsOneWidget);
      });
    }

    testWidgets('the day limit on a ticket', (tester) async {
      server.onPost = (_) async =>
          SupportServer.refuse(429, 'rate_limited', 'support_message_limit');
      await pump(
        tester,
        home: SupportTicketThread(
          ticketId: 'tkt_1',
          repository: SupportTicketRepository(),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-ticket-reply')),
        'And now?',
      );
      await tester.tap(find.byKey(const ValueKey('support-ticket-reply-send')));
      await tester.pumpAndSettle();
      expect(find.text(L10n.current.supportMessageLimit), findsOneWidget);
      expect(find.text(L10n.current.supportReplyFailed), findsNothing);
      expect(find.text('And now?'), findsOneWidget);
    });
  });

  group('Android back', () {
    testWidgets('one page back, then the app goes to the background', (
      tester,
    ) async {
      var left = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') left++;
          return null;
        },
      );
      await pump(tester);
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('BEHIND')),
        ),
      );
      await tester.pumpAndSettle();
      block();
      await tester.pumpAndSettle();
      await tester.tap(contact);
      await tester.pumpAndSettle();
      expect(find.byType(SupportMessages), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SupportMessages), findsNothing);
      expect(contact, findsOneWidget);
      expect(left, 0);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(left, 1);
      expect(find.text('BEHIND'), findsOneWidget, reason: 'never the app');

      RiderModeration.current.value = RiderModeration.none;
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('BEHIND'), findsNothing, reason: 'as before');
      expect(left, 1);
    });
  });

  group('no location question', () {
    late _Geolocator phone;
    setUp(() {
      final before = GeolocatorPlatform.instance;
      GeolocatorPlatform.instance = phone = _Geolocator();
      addTearDown(() => GeolocatorPlatform.instance = before);
    });

    test('while blocked', () async {
      block();
      final location = LocationRepository();
      expect(await location.requestPermission(), LocationPermission.denied);
      expect(await location.requestPreciseLocation(), isFalse);
      expect(phone.asked, 0);
    });

    test('as before when not blocked', () async {
      await LocationRepository().requestPermission();
      expect(phone.asked, 1);
    });
  });

  testWidgets('the level is read every 60 s while the screen shows', (
    tester,
  ) async {
    var reads = 0;
    ModerationGate.debugReadLevel = () async {
      reads++;
      if (reads == 2) RiderModeration.current.value = RiderModeration.none;
    };
    await pump(tester);
    await tester.pump(const Duration(minutes: 3));
    expect(reads, 0, reason: 'not blocked');
    block();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 61));
    expect(reads, 1);
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(contact, findsNothing, reason: 'the block has ended');
    await tester.pump(const Duration(minutes: 5));
    expect(reads, 2);
  });

  testWidgets('a server that lets him not write: no topics, his tickets', (
    tester,
  ) async {
    block();
    server.guard = (request) => request.url.path.endsWith('/support/topics')
        ? SupportServer.refuse(403, 'forbidden', 'account_suspended')
        : null;
    await pump(tester);
    await tester.tap(contact);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-ticket-tkt_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-topic-other')), findsNothing);
    expect(find.byKey(const ValueKey('support-topics-retry')), findsNothing);
  });
}

class _Geolocator extends GeolocatorPlatform {
  int asked = 0;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.denied;

  @override
  Future<LocationPermission> requestPermission() async {
    asked++;
    return LocationPermission.whileInUse;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.reduced;

  @override
  Future<bool> openAppSettings() async => true;
}
