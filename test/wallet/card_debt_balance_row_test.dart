import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/card_debt_wallet_pm.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

import '../contracts/contract_fixtures.dart' show contractJson;

/// Wave 2 (d) Pay now, pictures d-1 / d-5: the card debt row inside the
/// Movera balance card. States open / next_payment / disputed / paid; no Pay
/// now while disputed; payNowNoCard with no card and no wallet; one POST per
/// tap (double tap safe), then "Paid. Receipt sent." and onPaid.
class _Confirmer implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String id) async =>
      const CardActionSucceeded();
}

CardDebt _debt(CardDebtStatus status, {String? stop, String? last4}) =>
    CardDebt(
      tripId: 'trp_1',
      amount: const Money(17900, 'SEK'),
      status: status,
      createdAt: DateTime.utc(2026, 12, 10, 8),
      stopReason: stop,
      paymentMethodLast4: last4,
    );

SavedCard _card(String id, String last4) => SavedCard(
  id: id,
  brand: 'visa',
  last4: last4,
  expMonth: 8,
  expYear: DateTime.now().year + 2,
  holder: '',
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late List<http.Request> calls;
  late int paidCalls;
  var declineNext = false;
  var notOpenNext = false;

  CardDebtPayer payer() => CardDebtPayer(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((r) async {
        calls.add(r);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (notOpenNext) {
          // C6 (row L-DEBT-ROW-STAYS): paid or waived elsewhere already.
          return http.Response(
            jsonEncode({
              'code': 'conflict',
              'message': 'card_debt_not_open',
              'requestId': 'r1',
              'retryable': false,
              'reason': 'card_debt_not_open',
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        if (declineNext) {
          return http.Response(
            jsonEncode({
              'code': 'conflict',
              'message': 'payment_declined',
              'requestId': 'r1',
              'retryable': false,
              'reason': 'payment_declined',
            }),
            402,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'tripId': 'trp_1',
            'amount': {'amountMinor': 17900, 'currency': 'SEK'},
            'status': 'paid',
            'createdAt': '2026-12-10T08:00:00Z',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    ),
    confirmer: _Confirmer(),
  );

  setUp(() {
    calls = [];
    paidCalls = 0;
    declineNext = false;
    notOpenNext = false;
  });

  Future<void> pump(
    WidgetTester tester,
    CardDebtStatus status, {
    String? wallet,
    String? card = 'pm_card_1',
    String? stop,
    String? last4,
    List<SavedCard> saved = const [],
    PlatformPaySheet? sheet,
    VoidCallback? onChange,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardDebtBalanceRow(
            debt: _debt(status, stop: stop, last4: last4),
            payer: payer(),
            walletMethod: wallet,
            savedCardId: card,
            savedCards: saved,
            onPaid: () => paidCalls++,
            walletPm: walletPmFrom(sheet ?? FakePlatformPaySheet()),
            savedCardName: 'VISA •••• 4242',
            onChangePaymentMethod: onChange,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final pay = find.byKey(const ValueKey('card-debt-balance-pay-trp_1'));

  for (final status in [CardDebtStatus.open, CardDebtStatus.nextPayment]) {
    testWidgets('$status: red Unpaid, reason line, Pay now', (tester) async {
      await pump(tester, status);
      expect(find.textContaining('Unpaid: '), findsOneWidget);
      expect(find.textContaining('179'), findsOneWidget);
      // The server tries by the day only while the debt is open.
      expect(
        find.text("A card payment failed. We'll try again tomorrow."),
        status == CardDebtStatus.open ? findsOneWidget : findsNothing,
      );
      expect(pay, findsOneWidget);
    });
  }

  // Every code the server stops the daily tries with (contract debtWallet
  // hardStopDeclineCodes, hardStopAdviceCodes, offSessionStopDeclineCodes).
  final contract =
      (contractJson('contract.json')! as Map<String, dynamic>)['debtWallet']
          as Map<String, dynamic>;
  List<String> codes(String key) => (contract[key] as List).cast<String>();
  final reason = find.byKey(const ValueKey('card-debt-balance-reason-trp_1'));
  String said(WidgetTester tester) => tester.widget<Text>(reason).data!;

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: the reason in the words of the contract', () {
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      String text(String key, {String last4 = ''}) =>
          ((contract['texts'] as Map)[key] as Map)[lang]
              .toString()
              .replaceAll('{amount}', formatMoney(const Money(17900, 'SEK')))
              .replaceAll(
                '{date}',
                cardDebtDate(_debt(CardDebtStatus.nextPayment)),
              )
              .replaceAll('{last4}', last4);
      for (final code in codes('offSessionStopDeclineCodes')) {
        expect(
          cardDebtReasonText(
            _debt(CardDebtStatus.nextPayment, stop: code, last4: '4242'),
            L10n.current,
          ),
          text('tryNeedsYou'),
          reason: code,
        );
      }
      for (final code in {
        ...codes('hardStopDeclineCodes'),
        ...codes('hardStopAdviceCodes'),
      }) {
        expect(
          cardDebtReasonText(
            _debt(CardDebtStatus.nextPayment, stop: code, last4: '4242'),
            L10n.current,
          ),
          text('tryStopped', last4: '4242'),
          reason: code,
        );
      }
    });
  }

  test('the stopped codes are those of the contract', () {
    expect(cardDebtStoppedCodes, {
      ...codes('hardStopDeclineCodes'),
      ...codes('hardStopAdviceCodes'),
    });
  });

  testWidgets('a stopped card without its number: no empty dots', (
    tester,
  ) async {
    await pump(tester, CardDebtStatus.nextPayment, stop: 'expired_card');
    expect(said(tester), L10n.current.cardDebtCardStopped);
    expect(pay, findsOneWidget);
  });

  testWidgets('tries used up: no promise of tomorrow, Pay now stays', (
    tester,
  ) async {
    await pump(tester, CardDebtStatus.nextPayment, stop: 'max_tries');
    expect(find.text(L10n.current.cardDebtTryTomorrow), findsNothing);
    expect(pay, findsOneWidget);
  });

  test('tomorrow only while the server really tries again', () {
    CardDebt debt(String status, int tries, int max, [String? stop]) =>
        CardDebt.fromWire({
          'tripId': 'trp_1',
          'amount': {'amountMinor': 17900, 'currency': 'SEK'},
          'status': status,
          'createdAt': '2026-12-10T08:00:00Z',
          'nextRetryAt': null,
          'tries': tries,
          'maxTries': max,
          'stopReason': stop,
        })!;
    final tomorrow = L10n.current.cardDebtTryTomorrow;
    String? words(CardDebt d) => cardDebtReasonText(d, L10n.current);
    expect(words(debt('open', 0, 8)), tomorrow);
    expect(words(debt('open', 7, 8)), tomorrow);
    expect(words(debt('open', 8, 8)), isNull);
    expect(words(debt('open', 5, 3)), isNull, reason: 'admin lowered it');
    expect(
      words(debt('next_payment', 8, 8, 'max_tries')),
      L10n.current.cardDebtMaxTries,
    );
    expect(words(debt('next_payment', 1, 8, 'a_later_code')), isNull);
    expect(words(debt('next_payment', 1, 8)), isNull);
  });

  testWidgets('no default card, one saved: Pay now takes it', (tester) async {
    await pump(
      tester,
      CardDebtStatus.open,
      card: null,
      saved: [_card('pm_a', '1111')],
    );
    expect(find.text(L10n.current.cardDebtPayNowNoCard), findsNothing);
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(jsonDecode(calls.single.body)['paymentMethodId'], 'pm_a');
    expect(paidCalls, 1);
  });

  testWidgets('no default card, two saved: the rider says which; closing '
      'pays nothing', (tester) async {
    await pump(
      tester,
      CardDebtStatus.open,
      card: null,
      saved: [_card('pm_a', '1111'), _card('pm_b', '2222')],
    );
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(pay);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('card-debt-method-pm_b')));
    await tester.pumpAndSettle();
    expect(jsonDecode(calls.single.body)['paymentMethodId'], 'pm_b');
  });

  testWidgets('a default card: paid with it at once, never a question', (
    tester,
  ) async {
    await pump(
      tester,
      CardDebtStatus.open,
      saved: [_card('pm_a', '1111'), _card('pm_b', '2222')],
    );
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(jsonDecode(calls.single.body)['paymentMethodId'], 'pm_card_1');
  });

  testWidgets('disputed: contract text, no Pay now', (tester) async {
    await pump(tester, CardDebtStatus.disputed);
    expect(find.textContaining('Our support team is looking'), findsOneWidget);
    expect(pay, findsNothing);
  });

  testWidgets('paid: green Paid. Receipt sent.', (tester) async {
    await pump(tester, CardDebtStatus.paid);
    expect(find.text('Paid. Receipt sent.'), findsOneWidget);
    expect(pay, findsNothing);
  });

  testWidgets('no card and no wallet: payNowNoCard, no button', (tester) async {
    await pump(tester, CardDebtStatus.open, card: null);
    expect(find.textContaining('Add a card to pay this now'), findsOneWidget);
    expect(pay, findsNothing);
  });

  testWidgets('a wallet on the phone alone offers Pay now', (tester) async {
    await pump(tester, CardDebtStatus.open, card: null, wallet: 'apple_pay');
    expect(pay, findsOneWidget);
  });

  testWidgets('saved card: one POST for a double tap, then paid', (
    tester,
  ) async {
    await pump(tester, CardDebtStatus.nextPayment);
    await tester.tap(pay);
    await tester.tap(pay, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(jsonDecode(calls.single.body), {'paymentMethodId': 'pm_card_1'});
    expect(calls.single.url.path, '/api/v1/rider/card-debts/trp_1/pay');
    expect(paidCalls, 1);
    expect(find.text('Paid. Receipt sent.'), findsOneWidget);
  });

  testWidgets('wallet first: sheet pm is sent, not the saved card', (
    tester,
  ) async {
    final sheet = FakePlatformPaySheet(
      result: const PlatformPaySucceeded('pm_wallet_9'),
    );
    await pump(tester, CardDebtStatus.open, wallet: 'google_pay', sheet: sheet);
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(sheet.calls.single.label, 'Movera');
    expect(jsonDecode(calls.single.body), {'paymentMethodId': 'pm_wallet_9'});
    expect(find.text('Paid. Receipt sent.'), findsOneWidget);
  });

  testWidgets('card_debt_not_open: the wallet is read again, so the row '
      'goes; one call only, nothing sent again', (tester) async {
    notOpenNext = true;
    await pump(tester, CardDebtStatus.open);
    await tester.tap(pay);
    await tester.tap(pay, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, hasLength(1), reason: 'never sent twice');
    expect(calls.single.url.path, '/api/v1/rider/card-debts/trp_1/pay');
    expect(paidCalls, 1, reason: 'the host reads the wallet again');
    expect(find.text(L10n.current.cardDebtNotOpen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('card-debt-balance-paid-trp_1')),
      findsNothing,
      reason: 'not shown as paid by this tap',
    );
    await tester.pump(const Duration(seconds: 5));
    expect(calls, hasLength(1), reason: 'no call later either');
  });

  testWidgets('wallet sheet closed: no call, Pay now again', (tester) async {
    await pump(
      tester,
      CardDebtStatus.open,
      wallet: 'apple_pay',
      sheet: FakePlatformPaySheet(result: const PlatformPayCancelled()),
    );
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(paidCalls, 0);
    expect(pay, findsOneWidget);
  });

  for (final (wallet, name) in [
    (null, 'VISA •••• 4242'),
    ('apple_pay', 'Apple Pay'),
    ('google_pay', 'Google Pay'),
  ]) {
    testWidgets('402 payment_declined with $name: d-6 sheet, Pay now again', (
      tester,
    ) async {
      declineNext = true;
      await pump(tester, CardDebtStatus.open, wallet: wallet);
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
      expect(find.textContaining('$name was declined'), findsOneWidget);
      expect(paidCalls, 0);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('declined-sheet')), findsNothing);
      expect(pay, findsOneWidget);
      expect(find.text('Paid. Receipt sent.'), findsNothing);
    });
  }

  testWidgets('declined: Change payment method calls the host', (tester) async {
    declineNext = true;
    var changed = 0;
    await pump(tester, CardDebtStatus.open, onChange: () => changed++);
    await tester.tap(pay);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change payment method'));
    await tester.pumpAndSettle();
    expect(changed, 1);
    expect(paidCalls, 0);
  });
}
