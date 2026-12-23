import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';

/// Fable research M1 (contract.json#cardPayments.holdShown, PSD2 art. 75):
/// the rider sees the amount held on her card BEFORE she confirms.
///
/// The server sends `cardHold { amount: Money }` on a `Quote` (zones with
/// card payments on only), on a `RouteQuote` of a ride held on a card (the
/// EXTRA amount, only when one is needed) and on the rider's
/// `TripProjection` (what is held now). The app shows it; it never works
/// one out.
abstract final class CardHold {
  /// The `cardHold` object's amount, or null when absent or malformed (no
  /// amount, zero or below, or not in [currency] when one is given).
  static Money? fromWire(Object? raw, {String? currency}) {
    if (raw is! Map) return null;
    final amount = Money.fromWire(raw['amount']);
    if (amount == null || amount.amountMinor <= 0) return null;
    if (currency != null && amount.currency != currency) return null;
    return amount;
  }

  /// Whether a payment row (Select Ride brand or contract method) pays by
  /// card: a card (`card`, `cards`, a saved `card:<id>`), Apple Pay or
  /// Google Pay. Cash and the wallet never do.
  static bool paysByCard(String brand) {
    final b = brand.trim().toLowerCase();
    return b == 'card' ||
        b == 'cards' ||
        b.startsWith('card:') ||
        b == 'apple' ||
        b == 'apple_pay' ||
        b == 'google' ||
        b == 'google_pay';
  }

  /// What the server really holds when Movera credit pays [creditMinor] of
  /// a quote of [totalMinor] whose full hold is [hold]:
  /// ceil((total - credit) x (100 + zone percent) / 100). The percent is
  /// read back from [hold]; when it does not fit, [hold] stays. Zero: the
  /// credit pays it all.
  static Money? afterCredit(
    Money? hold, {
    required int totalMinor,
    required int creditMinor,
  }) {
    if (hold == null || totalMinor <= 0 || creditMinor <= 0) return hold;
    int holdOf(int minor, int percent) => (minor * (100 + percent) + 99) ~/ 100;
    final percent = (hold.amountMinor * 100 / totalMinor).round() - 100;
    if (percent < 0 || holdOf(totalMinor, percent) != hold.amountMinor) {
      return hold;
    }
    final rest = totalMinor - creditMinor;
    return Money(rest <= 0 ? 0 : holdOf(rest, percent), hold.currency);
  }

  /// The hold to show for [brand]: [hold] when the rider pays by card,
  /// else null (never for cash, never without a server hold).
  ///
  /// With [creditPaysAll] (Movera credit covers the whole price) the server
  /// holds nothing (rideCard.ts placeCardHold): zero, so a booking whose
  /// credit is gone meanwhile is asked again instead of held unseen.
  static Money? shownFor(
    String brand,
    Money? hold, {
    bool creditPaysAll = false,
  }) {
    if (hold == null || !paysByCard(brand)) return null;
    return creditPaysAll ? Money(0, hold.currency) : hold;
  }
}

/// `POST /trips` answers 409 with reason `card_hold_changed` when the real
/// hold is higher than the `cardHoldShown` the app sent. Nothing is booked
/// and nothing is held; the rider gets a fresh price.
bool isCardHoldChanged(Object error) =>
    error is ApiError && error.reason == 'card_hold_changed';
