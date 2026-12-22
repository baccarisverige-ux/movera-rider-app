import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// PROMOTIONS price (contract 0.18.213): once a trip exists, the discount is
/// the trip's own: its `fareLines` carry `{ code: "discount", amount: {
/// amountMinor: -N, currency }, paidBy: "movera" }` from booking on. The
/// trip's `fare` stays the full fare; before boarding the rider is shown
/// `fare - N`. (From boarding on, the projection's `moveraCredit` and the
/// pay-in-car line are Movera credit batch 1's, not read here.)
abstract final class TripDiscount {
  /// What Movera takes off [trip]'s fare, in minor units of [currency]:
  /// the sum of its Movera-paid `discount` fare lines, never more than
  /// [fareMinor]. 0 when the trip has none (an older server, the country
  /// switch off, a discount someone else pays, another currency).
  static int minorOf(
    Map<dynamic, dynamic> trip, {
    required String currency,
    required int fareMinor,
  }) {
    final lines = trip['fareLines'];
    if (lines is! List) return 0;
    var off = 0;
    for (final line in lines) {
      if (line is! Map || line['code'] != 'discount') continue;
      if (line['paidBy'] != 'movera') continue;
      final amount = Money.fromWire(line['amount']);
      if (amount == null || amount.currency != currency) continue;
      off += amount.amountMinor.abs();
    }
    if (off <= 0 || fareMinor <= 0) return 0;
    return off > fareMinor ? fareMinor : off;
  }

  /// The ride is paid by card (card, Apple Pay, Google Pay): not in the car
  /// and not from the wallet. Only then the phone takes the discount off
  /// after boarding (server rule cardPays: the fare, less the wallet part,
  /// less this discount); in the car the server's own amounts say it.
  static bool byCard(String paymentMethod) {
    final method = paymentMethod.trim().toLowerCase();
    return method.isNotEmpty &&
        !method.contains('wallet') &&
        !method.contains('pay in car') &&
        !L10n.isCashLabel(method);
  }

  /// What the rider pays for the finished [trip]: its `fare`, on a card ride
  /// less the Movera discount. The fare itself in the car.
  static Money? chargedOf(Map<dynamic, dynamic> trip) {
    final fare = Money.fromWire(trip['fare']);
    final method = trip['paymentMethod'];
    if (fare == null || method is! String || !byCard(method)) return fare;
    return less(
      fare,
      minorOf(trip, currency: fare.currency, fareMinor: fare.amountMinor),
    );
  }

  /// [fare] less [discountMinor], never below 0.
  static Money less(Money fare, int discountMinor) {
    if (discountMinor <= 0) return fare;
    final pay = fare.amountMinor - discountMinor;
    return Money(pay < 0 ? 0 : pay, fare.currency);
  }

  /// [fareMajor] less [discountMinor], in whole units of [currency], never
  /// below 0. [fareMajor] itself without a discount (exactly as before).
  static double payMajor(double fareMajor, int discountMinor, String currency) {
    if (discountMinor <= 0) return fareMajor;
    final fare = Money.fromLegacyMajor(fareMajor, currency).amountMinor;
    final pay = fare - discountMinor;
    return Money(pay < 0 ? 0 : pay, currency).major;
  }
}
