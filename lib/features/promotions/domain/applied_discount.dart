import 'package:movera_rider/core/contracts/money.dart';

/// Where the one discount of a quote comes from (contract 0.18.213 draft
/// `Quote.appliedDiscount.source`). One discount per ride, never stacked.
enum DiscountSource {
  voucher,
  promotion,
  invite;

  static DiscountSource? fromWire(Object? raw) => switch (raw) {
    'voucher' => DiscountSource.voucher,
    'promotion' => DiscountSource.promotion,
    'invite' => DiscountSource.invite,
    _ => null,
  };
}

/// PROMOTIONS a4 (plan/PROMOTIONS-STEPS-S2.md P1): the automatic Movera
/// discount the server applied to a quote, `{source, id, amount, paidBy}`.
/// The app shows it; it never computes one. (Owner change 2026-12-09:
/// vouchers are entered on Wallet and credit the wallet; `voucher` is still
/// read so a server that sends it is not shown as no discount.)
class AppliedDiscount {
  const AppliedDiscount({
    required this.source,
    required this.id,
    required this.amount,
    this.paidByMovera = true,
  });

  final DiscountSource source;

  /// The voucher, promotion or invite id.
  final String id;

  /// What comes off the fare, always positive.
  final Money amount;

  /// Movera pays the discount (the driver is credited); `paidBy: movera`.
  final bool paidByMovera;

  /// The wire object, or null when absent or malformed (an older server or
  /// a quote without a discount).
  static AppliedDiscount? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final source = DiscountSource.fromWire(raw['source']);
    final id = raw['id'];
    final amount = Money.fromWire(raw['amount']);
    if (source == null || id is! String || id.trim().isEmpty) return null;
    if (amount == null || amount.amountMinor == 0) return null;
    return AppliedDiscount(
      source: source,
      id: id.trim(),
      amount: Money(amount.amountMinor.abs(), amount.currency),
      paidByMovera: raw['paidBy'] == null || raw['paidBy'] == 'movera',
    );
  }
}
