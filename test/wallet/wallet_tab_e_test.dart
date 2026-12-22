import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _debt(String trip, int minor, String status, String at) =>
    {
      'tripId': trip,
      'amount': {'amountMinor': minor, 'currency': 'SEK'},
      'status': status,
      'createdAt': at,
      'nextRetryAt': null,
    };

WalletController _wallet({
  required int shown,
  Map<String, dynamic>? cardDebt,
}) => WalletController(
  balances: ApiWalletRepository(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'ownerId': 'rdr_1',
            'balance': {'amountMinor': shown, 'currency': 'SEK'},
            'updatedAt': '2026-12-16T10:00:00Z',
            'cardDebt': ?cardDebt,
          }),
          200,
        ),
      ),
    ),
  ),
);

class _NoHistory implements WalletHistorySource {
  @override
  Future<WalletHistoryPage> load({String? cursor}) async =>
      const WalletHistoryPage(items: []);
}

/// Wave 2 (e, pictures e-wallet-1..3): the Wallet tab of Wallet & Payments.
/// The balance is the server's (debtWallet.shownBalance), never computed.
final _api = ApiClient(
  env: const AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid'),
  client: MockClient((_) async => http.Response('{}', 500)),
);

Future<void> _pump(
  WidgetTester tester,
  WalletController wallet, {
  bool vouchers = true,
  CardDebtPayer? payer,
  Future<void> Function(BuildContext context)? onChange,
  String? walletMethod,
  String? defaultCard = 'pm_default',
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        home: Scaffold(
          body: WalletHome(
            embedded: true,
            wallet: wallet,
            history: _NoHistory(),
            debtPayer: payer ?? CardDebtPayer.forApi(_api),
            onChangePaymentMethod: onChange,
            vouchersAvailable: () async => vouchers,
            defaultCardId: () async => defaultCard,
            savedCards: () async => const [],
            walletMethod: () async => walletMethod,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Switch _switch(WidgetTester tester) =>
    tester.widget<Switch>(find.byKey(const ValueKey('movera-balance-switch')));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  testWidgets('e-wallet-1: no debt, credit 0, switch off and disabled', (
    tester,
  ) async {
    await _pump(tester, _wallet(shown: 0));
    expect(find.byKey(const ValueKey('movera-gift-gap')), findsNothing);
    expect(find.text('Your wallet'), findsOneWidget);
    expect(
      find.text('Credit and vouchers for your Movera rides.'),
      findsOneWidget,
    );
    expect(find.text('MOVERA BALANCE'), findsOneWidget);
    expect(
      find.text('Movera credit: ${formatMoneyFull(const Money(0, 'SEK'))}'),
      findsOneWidget,
    );
    expect(
      find.text('Used first. The rest is paid with your payment method.'),
      findsOneWidget,
    );
    expect(find.text('Add voucher code'), findsOneWidget);
    expect(
      find.textContaining(
        'Gift cards and refunds are added here.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Your payment preferences are protected and can be changed anytime.',
      ),
      findsOneWidget,
    );
    final s = _switch(tester);
    expect(s.value, isFalse);
    expect(s.onChanged, isNull);
  });

  testWidgets('credit above 0: the switch starts ON; a tap turns it OFF '
      '(saved false), another tap ON (saved true)', (tester) async {
    final wallet = _wallet(shown: 5000);
    await _pump(tester, wallet);
    final key = find.byKey(const ValueKey('movera-balance-switch'));
    expect(_switch(tester).value, isTrue);
    await tester.tap(key);
    await tester.pumpAndSettle();
    expect(_switch(tester).value, isFalse);
    expect(await wallet.loadUseWalletFirst(), isFalse);
    await tester.tap(key);
    await tester.pumpAndSettle();
    expect(_switch(tester).value, isTrue);
    expect(await wallet.loadUseWalletFirst(), isTrue);
  });

  testWidgets('below 0 (a fee debt): "You owe", the switch disabled', (
    tester,
  ) async {
    await _pump(tester, _wallet(shown: -3500));
    expect(
      find.text('You owe ${formatMoneyFull(const Money(3500, 'SEK'))}'),
      findsOneWidget,
    );
    expect(_switch(tester).onChanged, isNull);
  });

  testWidgets('e-wallet-2: a card debt row (D) inside the balance card', (
    tester,
  ) async {
    await _pump(
      tester,
      _wallet(
        shown: -17900,
        cardDebt: {
          'total': {'amountMinor': 17900, 'currency': 'SEK'},
          'debts': [
            _debt('trp_a', 17900, 'next_payment', '2026-12-10T08:00:00Z'),
          ],
        },
      ),
    );
    expect(find.byKey(const ValueKey('wallet-tab-debt-trp_a')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('wallet-tab-card')),
        matching: find.byKey(const ValueKey('wallet-tab-debt-trp_a')),
      ),
      findsOneWidget,
    );
    // The credit line gives its place to the debt row.
    expect(find.byKey(const ValueKey('movera-credit-line')), findsNothing);
    expect(find.text('Add voucher code'), findsOneWidget);
  });

  testWidgets('e-wallet-3: a paid debt shows "Paid. Receipt sent."', (
    tester,
  ) async {
    await _pump(
      tester,
      _wallet(
        shown: 0,
        cardDebt: {
          'total': {'amountMinor': 0, 'currency': 'SEK'},
          'debts': [_debt('trp_a', 17900, 'paid', '2026-12-10T08:00:00Z')],
        },
      ),
    );
    expect(find.text('Paid. Receipt sent.'), findsOneWidget);
    // e-wallet-3: a paid debt keeps the credit line and its switch.
    expect(find.byKey(const ValueKey('movera-credit-line')), findsOneWidget);
    expect(find.byKey(const ValueKey('movera-balance-switch')), findsOneWidget);
  });

  testWidgets('vouchers off in the zone: no voucher row', (tester) async {
    await _pump(tester, _wallet(shown: 0), vouchers: false);
    expect(find.text('Add voucher code'), findsNothing);
    expect(
      find.textContaining(
        'Gift cards and refunds are added here.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    // Approved wallet picture: the hint is under "Used first…", 4 pt below,
    // aligned with it.
    final used = tester.getBottomLeft(
      find.byKey(const ValueKey('movera-used-first')),
    );
    final hint = tester.getTopLeft(
      find.byKey(const ValueKey('movera-gift-hint')),
    );
    expect(hint.dy - used.dy, moreOrLessEquals(4, epsilon: 0.5));
    expect(hint.dx, used.dx);
  });

  testWidgets('Swedish texts', (tester) async {
    L10n.use('sv');
    await _pump(tester, _wallet(shown: 0));
    expect(find.text('Din plånbok'), findsOneWidget);
    expect(
      find.textContaining(
        'Presentkort och återbetalningar läggs till här.',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('d-6 on the Wallet tab: declined, "Change payment method" '
      'opens the payment methods screen', (tester) async {
    final declining = CardDebtPayer.forApi(
      ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'code': 'conflict',
              'message': 'payment_declined',
              'requestId': 'r1',
              'retryable': false,
              'reason': 'payment_declined',
            }),
            402,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
    );
    var opened = 0;
    await _pump(
      tester,
      _wallet(
        shown: -17900,
        cardDebt: {
          'total': {'amountMinor': 17900, 'currency': 'SEK'},
          'debts': [_debt('trp_a', 17900, 'open', '2026-12-10T08:00:00Z')],
        },
      ),
      payer: declining,
      onChange: (_) async => opened++,
    );
    await tester.tap(find.byKey(const ValueKey('card-debt-balance-pay-trp_a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change payment method'));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('D-8: phone wallet ready, no card: Pay now is shown', (
    tester,
  ) async {
    await _pump(
      tester,
      _wallet(
        shown: -17900,
        cardDebt: {
          'total': {'amountMinor': 17900, 'currency': 'SEK'},
          'debts': [_debt('trp_a', 17900, 'open', '2026-12-10T08:00:00Z')],
        },
      ),
      walletMethod: 'apple_pay',
      defaultCard: null,
    );
    expect(
      find.byKey(const ValueKey('card-debt-balance-pay-trp_a')),
      findsOneWidget,
    );
  });

  testWidgets('D-8: no phone wallet (zone, key, phone or web), no card: '
      'Pay now is hidden', (tester) async {
    await _pump(
      tester,
      _wallet(
        shown: -17900,
        cardDebt: {
          'total': {'amountMinor': 17900, 'currency': 'SEK'},
          'debts': [_debt('trp_a', 17900, 'open', '2026-12-10T08:00:00Z')],
        },
      ),
      walletMethod: null,
      defaultCard: null,
    );
    expect(
      find.byKey(const ValueKey('card-debt-balance-pay-trp_a')),
      findsNothing,
    );
  });

  // Goldens beside the owner's pictures e-wallet-1..3 (EN + SV), Wallet tab
  // body only (the app bar and tab bar are the D-tab goldens').
  final pictures = <String, WalletController Function()>{
    'e_wallet_1_no_debt': () => _wallet(shown: 0),
    'e_wallet_2_debt': () => _wallet(
      shown: -17900,
      cardDebt: {
        'total': {'amountMinor': 17900, 'currency': 'SEK'},
        'debts': [
          // The picture's "try again tomorrow": the daily tries still run.
          _debt('trp_a', 17900, 'open', '2026-12-10T08:00:00Z'),
        ],
      },
    ),
    'e_wallet_3_paid': () => _wallet(
      shown: 0,
      cardDebt: {
        'total': {'amountMinor': 0, 'currency': 'SEK'},
        'debts': [_debt('trp_a', 17900, 'paid', '2026-12-10T08:00:00Z')],
      },
    ),
  };
  for (final lang in ['en', 'sv']) {
    for (final entry in pictures.entries) {
      testWidgets('golden ${entry.key} $lang', (tester) async {
        L10n.use(lang);
        await _pump(tester, entry.value());
        await expectLater(
          find.byType(WalletHome),
          matchesGoldenFile('goldens/${entry.key}_$lang.png'),
        );
      });
    }
  }
}
