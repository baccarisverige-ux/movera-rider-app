import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable security C1 (contract.json#cardPayments.refundDestinationCard and
/// refundDestinationCardTexts): a refund row with destination card goes back
/// to the card. The Wallet shows it with the contract's text in the rider's
/// language, never a "choose where" row, and neither the Wallet nor a refund
/// notification opens the choice page for it. Pay-in-car / wallet refunds
/// (destination null + choices) are unchanged.
void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });
  setUp(() => RideRestoreCoordinator.instance.authRootShowing = false);
  tearDown(() => L10n.use('en'));

  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  final texts =
      (contract['cardPayments'] as Map)['refundDestinationCardTexts'] as Map;

  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.staging.movera.example',
  );

  Map<String, Object?> refund({
    required String id,
    String trip = 'trp_1',
    int minor = 9900,
    String currency = 'SEK',
    String? destination,
    List<String>? choices,
    String status = 'done',
  }) => {
    'refundId': id,
    'tripId': trip,
    'amount': {'amountMinor': minor, 'currency': currency},
    'reason': 'Driver took a long way',
    'status': status,
    'destination': destination,
    'payoutStatus': null,
    'createdAt': '2026-12-15T10:00:00Z',
    if (choices != null) 'choices': choices,
  };

  final card = refund(id: 'rfd_card', destination: 'card');
  final rest = refund(
    id: 'rfd_rest',
    minor: 3050,
    choices: const ['wallet', 'swish', 'bank'],
  );

  ({RiderRefundsRepository repo, List<http.Request> requests}) server(
    List<Map<String, Object?>> items,
  ) {
    final requests = <http.Request>[];
    final api = ApiClient(
      env: staging,
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'items': items, 'nextCursor': null}),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'code': 'conflict',
            'message': 'Already chosen',
            'reason': 'destination_chosen',
          }),
          409,
        );
      }),
    );
    return (repo: RiderRefundsRepository(api: api), requests: requests);
  }

  Future<void> pumpCard(
    WidgetTester tester,
    RiderRefundsRepository repo, {
    String lang = 'en',
  }) async {
    L10n.use(lang);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: RefundsWaitingCard(repository: repo),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Wallet refund rows', () {
    for (final lang in ['en', 'sv', 'fr']) {
      testWidgets('$lang: a card refund shows the contract text, no choice', (
        tester,
      ) async {
        final s = server([card]);
        await pumpCard(tester, s.repo, lang: lang);
        expect(find.text(texts[lang] as String), findsOneWidget);
        expect(
          find.byKey(const ValueKey('refund-card-rfd_card')),
          findsOneWidget,
        );
        expect(find.textContaining('99'), findsOneWidget);
        // Never a "choose where" row for it.
        expect(
          find.byKey(const ValueKey('refund-waiting-rfd_card')),
          findsNothing,
        );
        expect(find.byType(InkWell), findsNothing);
        expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
        await tester.tap(find.text(texts[lang] as String));
        await tester.pumpAndSettle();
        expect(find.byType(RefundChoicePage), findsNothing);
        expect(s.requests.where((r) => r.method == 'POST'), isEmpty);
      });
    }

    testWidgets('card part + choosable rest: two rows, only the rest opens '
        'the choice', (tester) async {
      final s = server([card, rest]);
      await pumpCard(tester, s.repo);
      expect(find.text(texts['en'] as String), findsOneWidget);
      expect(
        find.byKey(const ValueKey('refund-card-rfd_card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('refund-waiting-rfd_rest')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('refund-waiting-rfd_card')),
        findsNothing,
      );
      expect(find.byType(InkWell), findsOneWidget);
      expect(find.textContaining('30,50\u00A0kr'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('refund-waiting-rfd_rest')));
      await tester.pumpAndSettle();
      final page = tester.widget<RefundChoicePage>(
        find.byType(RefundChoicePage),
      );
      expect(page.refund.refundId, 'rfd_rest');
    });

    testWidgets('the card-row cap never hides a waiting row: 5 card + 2 '
        'waiting refunds', (tester) async {
      final s = server([
        for (var i = 1; i <= 5; i++)
          refund(id: 'rfd_card$i', destination: 'card'),
        refund(id: 'rfd_wait1', choices: const ['wallet', 'bank']),
        refund(id: 'rfd_wait2', choices: const ['wallet', 'swish', 'bank']),
      ]);
      await pumpCard(tester, s.repo);
      // Every waiting row shows and is clickable.
      for (final id in ['rfd_wait1', 'rfd_wait2']) {
        final row = find.byKey(ValueKey('refund-waiting-$id'));
        expect(row, findsOneWidget, reason: id);
        expect(tester.widget<InkWell>(row).onTap, isNotNull, reason: id);
      }
      expect(find.byType(InkWell), findsNWidgets(2));
      // Only the card (information) rows are capped, newest first.
      expect(
        find.byKey(const ValueKey('refund-card-rfd_card1')),
        findsOneWidget,
      );
      expect(
        find.text(texts['en'] as String),
        findsNWidgets(RiderRefundsRepository.cardRowsShown),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('refund-waiting-rfd_wait2')),
      );
      await tester.tap(find.byKey(const ValueKey('refund-waiting-rfd_wait2')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RefundChoicePage>(find.byType(RefundChoicePage))
            .refund
            .refundId,
        'rfd_wait2',
      );
    });

    testWidgets('pay-in-car / wallet refund unchanged: waiting row only', (
      tester,
    ) async {
      final s = server([rest]);
      await pumpCard(tester, s.repo);
      expect(
        find.byKey(const ValueKey('refund-waiting-rfd_rest')),
        findsOneWidget,
      );
      expect(find.text(texts['en'] as String), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
    });

    testWidgets('a chosen wallet refund and an unknown destination show '
        'nothing', (tester) async {
      final s = server([
        refund(id: 'rfd_w', destination: 'wallet'),
        refund(id: 'rfd_x', destination: 'crypto', choices: const ['wallet']),
      ]);
      await pumpCard(tester, s.repo);
      expect(find.byType(InkWell), findsNothing);
      expect(find.text(texts['en'] as String), findsNothing);
    });
  });

  group('refund notification deep link', () {
    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, __) => MaterialApp(
            navigatorKey: moveraNavigatorKey,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Text('HOME-ROOT'),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a card-only refund never opens the choice page', (
      tester,
    ) async {
      await pumpApp(tester);
      final s = server([
        card,
        // Even a malformed card row that lists choices is not choosable.
        refund(
          id: 'rfd_card2',
          destination: 'card',
          choices: const ['wallet', 'bank'],
        ),
      ]);
      late bool opened;
      await tester.runAsync(() async {
        opened = await openRefundFromNotification('trp_1', repository: s.repo);
      });
      await tester.pumpAndSettle();
      expect(opened, isFalse);
      expect(find.byType(RefundChoicePage), findsNothing);
      expect(s.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('card part + rest: the rest opens, never the card row', (
      tester,
    ) async {
      await pumpApp(tester);
      final s = server([card, rest]);
      late bool opened;
      await tester.runAsync(() async {
        opened = await openRefundFromNotification('trp_1', repository: s.repo);
      });
      await tester.pumpAndSettle();
      expect(opened, isTrue);
      final page = tester.widget<RefundChoicePage>(
        find.byType(RefundChoicePage),
      );
      expect(page.refund.refundId, 'rfd_rest');
    });
  });
}
