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
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P3 step 8 point 3 (owner W4a; contract v0.18.228 debtWallet.texts
/// walletRow / payNow, errorTexts.card_debt_disputed): the Wallet tab shows,
/// under the existing "You owe X" line, one row per card debt ("Ride on
/// {date}" + amount + Pay now); a disputed debt is text only. Nothing else in
/// the tab changes: with no card debt it is pixel-identical to main (the
/// goldens below were taken from main's wallet.dart, before this change).
///
/// Made again on 2027-01-02 for the new rider design (owner; 11-planbok.png),
/// look only. Update the no-debt goldens ONLY from main's code:
///   flutter test --update-goldens test/card_debt_228/wallet_tab_card_debt_test.dart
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

Future<void> _pump(WidgetTester tester, WalletController wallet) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, _) => MaterialApp(
        home: WalletHome(wallet: wallet, history: _NoHistory()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  group('no card debt: the tab is exactly main', () {
    testWidgets('balance 0', (tester) async {
      await _pump(tester, _wallet(shown: 0));
      expect(find.byKey(const ValueKey('wallet-card-debts')), findsNothing);
      await expectLater(
        find.byType(WalletHome),
        matchesGoldenFile('goldens/wallet_tab_no_debt_zero.png'),
      );
    });

    testWidgets(
      'a fee debt only (older model): "You owe" as on main, no rows',
      (tester) async {
        await _pump(tester, _wallet(shown: -3500));
        expect(
          find.text('You owe ${formatMoney(const Money(3500, 'SEK'))}'),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('wallet-card-debts')), findsNothing);
        await expectLater(
          find.byType(WalletHome),
          matchesGoldenFile('goldens/wallet_tab_no_debt_fee.png'),
        );
      },
    );
  });

  testWidgets(
    'card debts: "You owe" the shown balance, one row per debt, Pay now only on a payable one',
    (tester) async {
      await _pump(
        tester,
        _wallet(
          shown: -25000,
          cardDebt: {
            'total': {'amountMinor': 25000, 'currency': 'SEK'},
            'debts': [
              _debt('trp_a', 18000, 'next_payment', '2026-12-10T08:00:00Z'),
              _debt('trp_b', 7000, 'open', '2026-12-12T08:00:00Z'),
              _debt('trp_c', 3000, 'disputed', '2026-12-13T08:00:00Z'),
            ],
          },
        ),
      );
      expect(
        find.text('You owe ${formatMoney(const Money(25000, 'SEK'))}'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('wallet-card-debts')), findsOneWidget);
      final date = L10n.formatDate(
        DateTime.utc(2026, 12, 10, 8).toLocal(),
        'yMMMd',
      );
      expect(find.text('Ride on $date'), findsOneWidget);
      expect(
        find.text('Unpaid: ${formatMoney(const Money(18000, 'SEK'))}'),
        findsOneWidget,
      );
      expect(find.text('Pay now'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('card-debt-pay-trp_c')), findsNothing);
      expect(
        find.text(
          'Our support team is looking at this amount. You do not need to pay it now.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
