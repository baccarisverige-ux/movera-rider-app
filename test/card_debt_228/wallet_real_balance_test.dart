import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_balance_text.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P3 step 8 (contract v0.18.228 `debtWallet.shownBalance`; Fable audit
/// decision): GET /wallet sends the SHOWN balance (real − card debt) and
/// `cardDebt`. The data layer turns it back into the REAL balance for every
/// existing reader (walletOwed, walletFirstLocked, useWalletFirst, the
/// Pay-with owed row, walletCovers, walletSplitFor, the fare-raise and
/// wallet-only checks), so a card debt is never a fee and never comes off a
/// fare. Only the Wallet tab line and the side menu read the shown balance.
http.Response _wallet({
  required int shown,
  int? cardDebt,
  String currency = 'SEK',
}) => http.Response(
  jsonEncode({
    'ownerId': 'rdr_1',
    'balance': {'amountMinor': shown, 'currency': currency},
    'balances': [
      {'amountMinor': shown, 'currency': currency},
      {'amountMinor': 6500, 'currency': 'EUR'},
    ],
    'updatedAt': '2026-12-16T10:00:00Z',
    if (cardDebt != null)
      'cardDebt': {
        'total': {'amountMinor': cardDebt, 'currency': currency},
        'debts': [
          {
            'tripId': 'trp_1',
            'amount': {'amountMinor': cardDebt, 'currency': currency},
            'status': 'next_payment',
            'createdAt': '2026-12-10T08:00:00Z',
            'nextRetryAt': null,
          },
        ],
      },
  }),
  200,
);

ApiWalletRepository _repo({required int shown, int? cardDebt}) =>
    ApiWalletRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient(
          (_) async => _wallet(shown: shown, cardDebt: cardDebt),
        ),
      ),
    );

Future<RideSelectionController> _selection(ApiWalletRepository repo) async {
  final s = RideSelectionController(currency: 'SEK')..walletCurrency = 'SEK';
  s.setWalletBalance(await repo.loadBalance());
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RiderOutstanding.reset();
  });

  test(
    'card debt 300, real 0: every reader behaves exactly as with no debt',
    () async {
      final withDebt = _repo(shown: -30000, cardDebt: 30000);
      final none = _repo(shown: 0);
      expect(await withDebt.loadMoney(), const Money(0, 'SEK'));
      expect(await withDebt.loadBalance(), 0);
      final a = await _selection(withDebt);
      final b = await _selection(none);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      // (a) walletOwed / walletFirstLocked / useWalletFirst; (b) the Pay-with owed row reads walletOwed.
      expect(a.walletOwed, isNull);
      expect(a.walletFirstLocked, isFalse);
      expect(a.useWalletFirst, b.useWalletFirst);
      // (c) the split and what the wallet covers; (e) the wallet-only check (walletCovers).
      for (final price in [0.0, 1.0, 129.0]) {
        expect(a.walletCovers(price), b.walletCovers(price), reason: '$price');
        final sa = a.walletSplitFor(
          Money.fromLegacyMajor(price, 'SEK').amountMinor,
        );
        final sb = b.walletSplitFor(
          Money.fromLegacyMajor(price, 'SEK').amountMinor,
        );
        expect(sa.walletMinor, sb.walletMinor, reason: '$price');
        expect(sa.remainderMinor, sb.remainderMinor, reason: '$price');
      }
    },
  );

  test(
    'real 200 + card debt 300: the wallet still pays 200 of a fare (never the card debt)',
    () async {
      final repo = _repo(shown: -10000, cardDebt: 30000);
      expect(await repo.loadMoney(), const Money(20000, 'SEK'));
      final s = await _selection(repo);
      addTearDown(s.dispose);
      expect(s.walletOwed, isNull);
      expect(s.walletCovers(150), isTrue);
      expect(s.walletCovers(250), isFalse);
    },
  );

  test(
    'fee debt 200 + card debt 300: the fee behaviour is for 200 only',
    () async {
      final repo = _repo(shown: -50000, cardDebt: 30000);
      expect(await repo.loadMoney(), const Money(-20000, 'SEK'));
      final s = await _selection(repo);
      addTearDown(s.dispose);
      expect(s.walletOwed, const Money(20000, 'SEK'));
      expect(s.walletFirstLocked, isTrue);
    },
  );

  test(
    'the shown balance and card debt for the Wallet tab line and the side menu',
    () async {
      final repo = _repo(shown: -50000, cardDebt: 30000);
      final shown = await repo.loadShown();
      expect(shown.balance, const Money(-50000, 'SEK'));
      expect(shown.cardDebt!.total, const Money(30000, 'SEK'));
      final wallet = WalletController(balances: repo);
      final viaController = await wallet.loadShown();
      expect(viaController.balance, const Money(-50000, 'SEK'));
      expect(
        walletBalanceText(viaController.balance, youOwe: (a) => 'You owe $a'),
        'You owe ${formatMoney(const Money(50000, 'SEK'))}',
      );
      // Not on the server (demo / dev ledger): the shown balance is the balance, no card debt.
      final local = await WalletController().loadShown();
      expect(local.cardDebt, isNull);
    },
  );

  test(
    'balances: the asked currency is the real one, other currencies as sent; an older server unchanged',
    () async {
      expect(await _repo(shown: -30000, cardDebt: 30000).loadBalances(), const [
        Money(6500, 'EUR'),
      ]);
      expect(await _repo(shown: -10000, cardDebt: 30000).loadBalances(), const [
        Money(20000, 'SEK'),
        Money(6500, 'EUR'),
      ]);
      expect(await _repo(shown: -3500).loadMoney(), const Money(-3500, 'SEK'));
    },
  );
}
