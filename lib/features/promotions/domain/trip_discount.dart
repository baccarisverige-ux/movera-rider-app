import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';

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

  /// [method] is a card method: the ride's method id (`card:<id>`, `apple`,
  /// `google_pay`) or the wire value (`card`, `apple_pay`, `google_pay`),
  /// never a shown name.
  static bool byCard(String? method) {
    final id = method?.trim() ?? '';
    return id.startsWith('card:') || _cardMethods.contains(id);
  }

  static const _cardMethods = {
    'card',
    'apple',
    'apple_pay',
    'google',
    'google_pay',
  };

  /// [byCard] of a server [trip] or receipt. Klarna, Revolut Pay and Link
  /// come as `card` plus `appPaymentMethod`: not a card.
  static bool cardTrip(Map<dynamic, dynamic> trip) {
    final method = trip['paymentMethod'];
    final app = trip['appPaymentMethod'];
    return method is String &&
        byCard(method) &&
        !(app is String && isAppMethod(app));
  }

  /// Plan job 3 (contract `cardPart`, on the trip and on the receipt): what
  /// the promotion takes off a card ride's total, in minor units. Only when
  /// the server's own numbers agree: cardPart + the wallet part + the
  /// discount line (at most what the wallet leaves) = the total. Else 0, and
  /// the screens are as without a promotion: an older server without the
  /// field, a line dropped at boarding, any number that does not fit.
  static int cardOffOf(Map<dynamic, dynamic> trip) {
    final total = Money.fromWire(trip['total'] ?? trip['fare']);
    final card = Money.fromWire(trip['cardPart']);
    if (total == null || card == null || !cardTrip(trip)) return 0;
    if (card.currency != total.currency || card.amountMinor < 0) return 0;
    var wallet = 0;
    if (trip['walletPaid'] ?? trip['walletApplied'] case final Object raw) {
      final paid = Money.fromWire(raw);
      if (paid == null || paid.currency != total.currency) return 0;
      wallet = paid.amountMinor;
    }
    final left = total.amountMinor - wallet;
    final line = minorOf(
      trip,
      currency: total.currency,
      fareMinor: total.amountMinor,
    );
    final off = line < left ? line : left;
    if (wallet < 0 || off <= 0) return 0;
    return card.amountMinor + wallet + off == total.amountMinor ? off : 0;
  }

  /// What the rider pays for the finished [trip]: its `fare`, on a card ride
  /// less [cardOffOf].
  static Money? chargedOf(Map<dynamic, dynamic> trip) {
    final fare = Money.fromWire(trip['fare']);
    return fare == null ? null : less(fare, cardOffOf(trip));
  }

  /// What the receipt of the ended [trip] says the rider paid: `finish.total`
  /// (else its `fare`) less Movera's part. Movera's part counts only when the
  /// trip's own numbers agree, as on the receipt. Null when nothing was paid:
  /// it was cancelled before the rider was driven, or its payment is open.
  static Money? receiptTotalOf(Map<dynamic, dynamic> trip) {
    final finish = trip['finish'];
    final driven = finish is Map ? Money.fromWire(finish['total']) : null;
    if (trip['status'] != 'completed') {
      final payment = trip['paymentStatus'];
      if (driven == null ||
          (payment != null && !_paidStatuses.contains(payment))) {
        return null;
      }
    }
    final total = driven ?? Money.fromWire(trip['fare']);
    if (total == null) return null;
    if (cardTrip(trip)) {
      // The server's list has no `cardPart` (it is the receipt's: contract
      // finish.receipt.fields247). It is the price less the wallet's part and
      // Movera's line, never below 0, so the same three numbers say it here.
      if (trip['cardPart'] == null) {
        final raw = trip['walletPaid'] ?? trip['walletApplied'];
        final wallet = Money.fromWire(raw);
        if (raw != null && wallet?.currency != total.currency) return total;
        final left = total.amountMinor - (wallet?.amountMinor ?? 0);
        return less(
          total,
          minorOf(trip, currency: total.currency, fareMinor: left),
        );
      }
      return less(total, cardOffOf({...trip, 'total': total.toJson()}));
    }
    final credit = Money.fromWire(trip['moveraCredit']);
    final line = minorOf(
      trip,
      currency: total.currency,
      fareMinor: total.amountMinor,
    );
    final agrees =
        credit != null &&
        credit.currency == total.currency &&
        credit.amountMinor == line;
    return less(total, agrees ? line : 0);
  }

  static const _paidStatuses = {'captured', 'partially_refunded', 'refunded'};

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
