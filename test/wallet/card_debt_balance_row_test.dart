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
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/card_debt_wallet_pm.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';

/// Wave 2 (d) Pay now, pictures d-1 / d-5: the card debt row inside the
/// Movera balance card. States open / next_payment / disputed / paid; no Pay
/// now while disputed; payNowNoCard with no card and no wallet; one POST per
/// tap (double tap safe), then "Paid. Receipt sent." and onPaid.
class _Confirmer implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String id) async =>
      const CardActionSucceeded();
}

CardDebt _debt(CardDebtStatus status) => CardDebt(
  tripId: 'trp_1',
  amount: const Money(17900, 'SEK'),
  status: status,
  createdAt: DateTime.utc(2026, 12, 10, 8),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late List<http.Request> calls;
  late int paidCalls;
  var declineNext = false;

  CardDebtPayer payer() => CardDebtPayer(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((r) async {
        calls.add(r);
        await Future<void>.delayed(const Duration(milliseconds: 50));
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
  });

  Future<void> pump(
    WidgetTester tester,
    CardDebtStatus status, {
    String? wallet,
    String? card = 'pm_card_1',
    PlatformPaySheet? sheet,
    VoidCallback? onChange,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardDebtBalanceRow(
            debt: _debt(status),
            payer: payer(),
            walletMethod: wallet,
            savedCardId: card,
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
      expect(
        find.text("A card payment failed. We'll try again tomorrow."),
        findsOneWidget,
      );
      expect(pay, findsOneWidget);
    });
  }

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
    testWidgets('402 payment_declined with ${name}: d-6 sheet, Pay now again', (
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
