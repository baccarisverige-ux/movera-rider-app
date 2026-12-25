import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';
import '../ride_selection/real_fonts.dart';

/// Plan job 13 (B8, owner 2026-12-22): a card refund is one plain row under
/// "Movera credit", above "Add voucher code", only while it is on its way.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  Map<String, Object?> refund({
    String id = 'rfd_1',
    int minor = 300,
    String currency = 'SEK',
    String? destination = 'card',
    int daysAgo = 1,
    String status = 'done',
    List<String>? choices,
    int? sentMinor,
    bool givenBack = false,
  }) => {
    'refundId': id,
    'tripId': 'trp_1',
    'amount': {'amountMinor': minor, 'currency': currency},
    'reason': 'x',
    'status': status,
    'destination': destination,
    'payoutStatus': null,
    'createdAt': DateTime.now()
        .subtract(Duration(days: daysAgo))
        .toUtc()
        .toIso8601String(),
    'choices': ?choices,
    // Contract v0.18.245: Stripe has sent it.
    if (destination == 'card')
      'cardRefund': {
        'state': givenBack ? 'given_back' : 'sent',
        if (givenBack)
          'givenBackAt': DateTime.now()
              .subtract(Duration(days: daysAgo))
              .toUtc()
              .toIso8601String(),
        if (sentMinor != null)
          'amount': {'amountMinor': sentMinor, 'currency': currency},
      },
  };

  var reads = 0;
  RiderRefundsRepository serving(List<Map<String, Object?>> items) {
    reads = 0;
    return RiderRefundsRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          reads++;
          return http.Response(
            jsonEncode({'items': items, 'nextCursor': null}),
            200,
          );
        }),
      ),
    );
  }

  Future<void> show(
    WidgetTester tester,
    List<Map<String, Object?>> items, {
    bool voucher = true,
    bool walletSwitch = false,
    double pixels = 1,
  }) async {
    tester.view.physicalSize = const Size(402, 874) * pixels;
    tester.view.devicePixelRatio = pixels;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.white,
          body: WalletPaymentsTab(
            key: UniqueKey(),
            refunds: serving(items),
            controller: Harness(balance: const Money(0)).controller,
            onWalletFirstChanged: walletSwitch ? (_) {} : null,
            onAddVoucher: voucher ? () async => false : null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (lang, title, days) in [
    ('en', '3,00\u00A0kr refunded to your card.', 'It can take 5–10 days.'),
    (
      'sv',
      '3,00\u00A0kr har återbetalats till ditt kort.',
      'Det kan ta 5–10 dagar.',
    ),
    (
      'fr',
      '3,00\u00A0kr remboursés sur votre carte.',
      'Cela peut prendre 5 à 10 jours.',
    ),
  ]) {
    testWidgets('$lang: one row under Movera credit, above the voucher row', (
      tester,
    ) async {
      L10n.use(lang);
      await show(tester, [refund()]);
      expect(find.text(title), findsOneWidget);
      expect(find.text(days), findsOneWidget);
      expect(find.text(L10n.current.refundToCard), findsNothing);
      double y(Finder f) => tester.getTopLeft(f).dy;
      final credit = find.byKey(const ValueKey('movera-credit-line'));
      final voucher = find.byKey(const ValueKey('movera-add-voucher'));
      expect(y(credit), lessThan(y(find.text(title))));
      expect(y(find.text(days)), lessThan(y(voucher)));
      // The same left edge as the credit line; nothing to tap.
      expect(
        tester.getTopLeft(find.text(title)).dx,
        tester.getTopLeft(credit).dx,
      );
      expect(
        find.ancestor(of: find.text(title), matching: find.byType(InkWell)),
        findsNothing,
      );
      expect(reads, 1);
    });
  }

  // Contract 0.18.293 refundDestinationCardRow.givenBack (second check of
  // server #507): Movera gave the money back another way (Swish, bank, by
  // hand). The words: approved by the owner 2026-12-25.
  for (final (lang, title, help) in [
    (
      'en',
      '3,00\u00A0kr paid back to you.',
      "Can't find the money? Contact support.",
    ),
    (
      'sv',
      '3,00\u00A0kr har betalats tillbaka till dig.',
      'Hittar du inte pengarna? Kontakta support.',
    ),
    (
      'fr',
      '3,00\u00A0kr vous ont été remboursés.',
      "Vous ne trouvez pas l'argent\u00A0? Contactez le support.",
    ),
  ]) {
    testWidgets('$lang: given back another way: never told as sent to the '
        'card', (tester) async {
      L10n.use(lang);
      final row = refund(givenBack: true)..['paymentMethod'] = 'apple_pay';
      await show(tester, [row]);
      expect(find.text(title), findsOneWidget);
      expect(find.text(help), findsOneWidget);
      expect(find.text(L10n.current.cardRefundRowDays), findsNothing);
      expect(find.text(L10n.current.refundToCard), findsNothing);
      final words = [
        for (final e
            in find
                .descendant(
                  of: find.byKey(const ValueKey('refund-card-rfd_1')),
                  matching: find.byType(Text),
                )
                .evaluate())
          (e.widget as Text).data!.toLowerCase(),
      ].join(' ');
      for (final place in ['card', 'kort', 'carte', 'bank', 'swish', 'apple']) {
        expect(words, isNot(contains(place)));
      }
    });
  }

  testWidgets('given back another way: told for 14 days, and only when done', (
    tester,
  ) async {
    await show(tester, [refund(givenBack: true, daysAgo: 13)]);
    expect(find.textContaining('paid back'), findsOneWidget);
    await show(tester, [refund(givenBack: true, daysAgo: 15)]);
    expect(find.textContaining('paid back'), findsNothing);
    await show(tester, [refund(givenBack: true, status: 'pending_approval')]);
    expect(find.textContaining('paid back'), findsNothing);
  });

  testWidgets('no refund, or one older than 14 days: no row', (tester) async {
    await show(tester, []);
    expect(find.textContaining('refunded'), findsNothing);
    await show(tester, [refund(daysAgo: 15)]);
    expect(find.textContaining('refunded'), findsNothing);
    expect(find.text(L10n.current.refundToCard), findsNothing);
    await show(tester, [refund(daysAgo: 13)]);
    expect(find.textContaining('refunded'), findsOneWidget);
  });

  testWidgets('a refund that is not done is never told as refunded', (
    tester,
  ) async {
    for (final status in ['pending_approval', 'rejected']) {
      await show(tester, [refund(status: status)]);
      expect(find.textContaining('refunded'), findsNothing, reason: status);
    }
  });

  // OPEN, the owner decides (found 2026-12-22): the old box also showed a card
  // refund that waits for approval; the tab now shows nothing for it. This
  // test records today's behaviour, it does not say that it is right.
  testWidgets('a card refund that waits for approval: the old box showed it, '
      'the tab shows nothing', (tester) async {
    final items = [refund(status: 'pending_approval')];
    final amount = find.textContaining('3,00');
    final old = find.byKey(const ValueKey('refund-card-rfd_1'));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RefundsWaitingCard(repository: serving(items))),
      ),
    );
    await tester.pumpAndSettle();
    expect(old, findsOneWidget);
    expect(amount, findsOneWidget);

    await show(tester, items);
    expect(reads, 1);
    expect(old, findsNothing);
    expect(amount, findsNothing);
  });

  testWidgets('a refund that waits for a choice keeps its box on top', (
    tester,
  ) async {
    await show(tester, [
      refund(),
      refund(id: 'rfd_2', destination: null, choices: ['wallet', 'bank']),
    ]);
    final waiting = find.byKey(const ValueKey('refund-waiting-rfd_2'));
    expect(waiting, findsOneWidget);
    expect(
      tester.getTopLeft(waiting).dy,
      lessThan(tester.getTopLeft(find.textContaining('refunded')).dy),
    );
  });

  testWidgets('no voucher row in the zone: the row still shows', (
    tester,
  ) async {
    await show(tester, [refund()], voucher: false);
    expect(find.textContaining('refunded'), findsOneWidget);
  });

  // Beside job-13-approved-row.png: the picture has the balance switch, the
  // shipped tab has none (owner answer 3, 2026-12-17).
  for (final (name, lang, walletSwitch, items) in [
    ('picture_en', 'en', true, [refund()]),
    ('picture_no_refund_en', 'en', true, <Map<String, Object?>>[]),
    ('shipped_en', 'en', false, [refund()]),
    ('shipped_sv', 'sv', false, [refund()]),
    ('shipped_fr', 'fr', false, [refund()]),
    ('rest_en', 'en', false, [refund(minor: 8000, sentMinor: 5000)]),
    ('rest_sv', 'sv', false, [refund(minor: 8000, sentMinor: 5000)]),
    ('rest_fr', 'fr', false, [refund(minor: 8000, sentMinor: 5000)]),
    ('given_back_en', 'en', false, [refund(givenBack: true)]),
    ('given_back_sv', 'sv', false, [refund(givenBack: true)]),
    ('given_back_fr', 'fr', false, [refund(givenBack: true)]),
  ]) {
    testWidgets('golden: card refund row $name', (tester) async {
      L10n.use(lang);
      await show(tester, items, walletSwitch: walletSwitch, pixels: 2);
      await expectLater(
        find.byType(WalletPaymentsTab),
        matchesGoldenFile('../payments/goldens/job13_$name.png'),
      );
    });
  }
}
