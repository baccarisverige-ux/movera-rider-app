import 'package:movera_rider/core/contracts/money.dart';

/// Owner 2026-12-09: a voucher code typed on Wallet & Payments is redeemed
/// into the wallet balance (Movera-funded). The server endpoint comes from
/// the promotions builder (POST redeem voucher -> wallet credit); until it
/// lands the app uses [FixtureVoucherRedeemer] behind the pay-in-car wallet
/// setting (OFF).
sealed class VoucherOutcome {
  const VoucherOutcome();
}

/// The code was redeemed: [amount] was added to the wallet.
class VoucherCredited extends VoucherOutcome {
  const VoucherCredited(
    this.amount, {
    this.balance,
    this.alreadyRedeemed = false,
  });
  final Money amount;

  /// The wallet balance after the credit, when the server sends it.
  final Money? balance;

  /// The server had already credited this code to this rider (a retry):
  /// nothing new was added.
  final bool alreadyRedeemed;
}

class VoucherInvalid extends VoucherOutcome {
  const VoucherInvalid();
}

class VoucherUsed extends VoucherOutcome {
  const VoucherUsed();
}

class VoucherExpired extends VoucherOutcome {
  const VoucherExpired();
}

/// Network or server error: nothing is known to be redeemed.
class VoucherFailed extends VoucherOutcome {
  const VoucherFailed();
}

/// The code shape the server takes (after trim and upper case).
final voucherCodeShape = RegExp(r'^[A-Z0-9-]{4,24}$');

abstract interface class VoucherRedeemer {
  /// Redeems [code] into the wallet of [currency].
  Future<VoucherOutcome> redeem(String code, {required String currency});
}

/// Test/demo stand-in until the promotions endpoint lands. Codes are
/// matched case-insensitively; each code can be used once.
class FixtureVoucherRedeemer implements VoucherRedeemer {
  FixtureVoucherRedeemer({Map<String, int>? codes, Set<String>? expired})
    : _codes = codes ?? const {'MOVERA50': 5000},
      _expired = expired ?? const {'OLD2025'};

  final Map<String, int> _codes;
  final Set<String> _expired;
  final Set<String> _used = {};

  @override
  Future<VoucherOutcome> redeem(String code, {required String currency}) async {
    final key = code.trim().toUpperCase();
    if (_expired.contains(key)) return const VoucherExpired();
    final minor = _codes[key];
    if (minor == null) return const VoucherInvalid();
    if (!_used.add(key)) return const VoucherUsed();
    return VoucherCredited(Money(minor, currency));
  }
}
