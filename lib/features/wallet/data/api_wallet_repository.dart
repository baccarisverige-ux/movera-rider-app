import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/domain/wallet_balance_repository.dart';

/// The rider's wallet on the server, one balance per currency (contract
/// v0.18.28 §51, `contract.json#walletCurrency`; Movera fix job 6, owner Q4
/// 2026-11-04: "balances per currency from now on").
///
/// `GET /api/v1/wallet?currency=EUR` →
/// `Wallet {ownerId, balance: Money, balances: [Money], updatedAt}`. The
/// server owns every movement (a refund to the wallet, the part of a fare the
/// wallet pays): the movement methods never change money on the device, they
/// read the server's balance again and return it (the interface's
/// "a server implementation ignores the `previous` balance").
///
/// A balance only ever pays trips in its own currency; nothing is converted
/// or added across currencies.
class ApiWalletRepository
    implements WalletBalanceRepository, ServerBackedRepository {
  ApiWalletRepository({
    required ApiClient api,
    this.currency = Money.defaultCurrency,
  }) : _api = api;

  static const path = '/api/v1/wallet';

  final ApiClient _api;

  @override
  final String currency;

  @override
  bool get available => true;

  /// The server has no wallet top-up yet: no card is charged for one.
  @override
  bool get topUpAvailable => false;

  @override
  WalletBalanceRepository inCurrency(String currency) =>
      currency == this.currency
      ? this
      : ApiWalletRepository(api: _api, currency: currency);

  Future<Map<String, dynamic>> _read() =>
      _api.get('$path?currency=${Uri.encodeQueryComponent(currency)}');

  /// The REAL balance in [currency], in minor units. P3 (v0.18.228
  /// debtWallet.shownBalance; Fable audit decision): the server sends the
  /// SHOWN balance (real − card debt) to this app, so the card debt is added
  /// back here and every reader of the balance (Use wallet balance first,
  /// the wallet split, the fee debt) keeps reading the real one. A card debt
  /// is never paid from a fare and is never an unpaid fee. An older server
  /// sends the real balance and no cardDebt: unchanged.
  Future<Money> loadMoney() async => _realOf(await _read());

  /// The SHOWN balance (may be below 0 from a card debt) and its card debt:
  /// only the Wallet tab line and the side menu read it.
  Future<WalletShown> loadShown() async {
    final json = await _read();
    return WalletShown(_shownOf(json), cardDebtOf(json, currency));
  }

  Money _shownOf(Map<String, dynamic> json) {
    final balance = Money.fromWire(json['balance']);
    if (balance != null && balance.currency == currency) return balance;
    for (final money in balancesOf(json)) {
      if (money.currency == currency) return money;
    }
    return Money(0, currency);
  }

  Money _realOf(Map<String, dynamic> json) =>
      realBalanceOf(_shownOf(json), cardDebtOf(json, currency));

  /// Every non-zero balance the rider holds, one per currency (never summed):
  /// [currency]'s is the real one (its card debt is known); the server sends
  /// a card debt only for the asked currency, so the others are as sent.
  Future<List<Money>> loadBalances() async {
    final json = await _read();
    final real = _realOf(json);
    final out = <Money>[];
    var seen = false;
    for (final money in balancesOf(json)) {
      if (money.currency == currency) {
        seen = true;
        if (real.amountMinor != 0) out.add(real);
      } else {
        out.add(money);
      }
    }
    if (!seen && real.amountMinor != 0) out.insert(0, real);
    return out;
  }

  /// P3 (v0.18.228 `Wallet.cardDebt`): the card debt of [currency]; an
  /// older server (or none in that currency) gives null.
  static WalletCardDebt? cardDebtOf(
    Map<String, dynamic> json,
    String currency,
  ) => WalletCardDebt.fromWire(json['cardDebt'], currency: currency);

  /// `Wallet.balances` (v0.18.28); an older server sends only `balance`.
  static List<Money> balancesOf(Map<String, dynamic> json) {
    final raw = json['balances'];
    if (raw is List) {
      return [
        for (final item in raw)
          if (Money.fromWire(item) case final Money money
              when money.amountMinor != 0)
            money,
      ];
    }
    final one = Money.fromWire(json['balance']);
    return one == null || one.amountMinor == 0 ? const [] : [one];
  }

  @override
  Future<double> loadBalance() async {
    final money = await loadMoney();
    return money.amountMinor / Money.minorPerMajor(money.currency);
  }

  @override
  Future<double> creditTopUp({
    required String paymentIntentId,
    required double previous,
    required double amount,
  }) => loadBalance();

  @override
  Future<double> debitRide({
    String? rideId,
    required double previous,
    required double amount,
  }) => loadBalance();

  @override
  Future<double> refund({required double previous, required double amount}) =>
      loadBalance();
}
