import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';

/// PROMOTIONS wire (contract 0.18.213): `POST /trips` answers 409 with reason
/// `discount_not_available` when the booked quote carried an applied
/// discount that can no longer be given (the promotion was paused or ended,
/// its budget or the rider's rides are used). Nothing is booked: the rider
/// never books at a price they were not shown; new quotes are asked.
bool isDiscountNotAvailable(Object error) =>
    error is ApiError && error.reason == 'discount_not_available';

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
    this.percentOff,
  });

  final DiscountSource source;

  /// The voucher, promotion or invite id.
  final String id;

  /// What comes off the fare, always positive.
  final Money amount;

  /// Movera pays the discount (the driver is credited); `paidBy: movera`.
  final bool paidByMovera;

  /// PROMOTIONS wire (0.18.213 `appliedDiscount.percentOff`): the promotion's
  /// percent, for the "N % promotion applied" band; null when not sent.
  final int? percentOff;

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
      percentOff: switch (raw['percentOff']) {
        final num p when p > 0 && p <= 100 => p.round(),
        _ => null,
      },
    );
  }
}

/// PROMOTIONS price (contract 0.18.213): the price to show for a 409
/// `price_changed_ask`. The server's `fresh:` amount is a full total (a
/// discount only ever comes in `appliedDiscount` / the discount fare
/// line), while every price the rider is shown and asked about is what
/// they pay. [fresh] is the server's amount; [totalMinor] and [offMinor]
/// are the total and the applied discount of the quote being booked. When
/// [fresh] is that quote's total, the rider pays it less the quote's
/// discount; any other amount is shown as it is (never less than the
/// server said).
Money priceAskPay(
  Money fresh, {
  required int totalMinor,
  required int offMinor,
  required String currency,
}) {
  if (offMinor <= 0 ||
      fresh.currency != currency ||
      fresh.amountMinor != totalMinor) {
    return fresh;
  }
  final pay = totalMinor - offMinor;
  return Money(pay < 0 ? 0 : pay, currency);
}
