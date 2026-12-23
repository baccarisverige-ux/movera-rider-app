part of 'set_pickup_page.dart';

// What Set pickup is opened with and answers (moved here from
// set_pickup_page.dart to keep it under the file size limit).

/// The ride the rider picked on the categories screen, as Set pickup shows it.
class SetPickupRide {
  const SetPickupRide({
    this.rideId,
    required this.name,
    required this.image,
    required this.seats,
    required this.etaMin,
    required this.tripMinutes,
    this.pickupMinutes,
  });

  /// route-eta-2026-12-01 (review round 2): the server's pickup time
  /// (Quote.pickupEtaSeconds) in minutes; null = none known, the minutes
  /// are not shown (never the catalogue's [etaMin]).
  final int? pickupMinutes;

  /// The category id ('movera', 'xl', …): the confirm sheet draws the
  /// same car as the category list ([RidePicture]); null = from the name.
  final String? rideId;

  final String name;
  final String image;
  final int seats;

  /// Minutes until the driver reaches the pickup.
  final int etaMin;

  /// Minutes from pickup to destination (the server quote's; null = not
  /// known, no arrival time is shown — review round 3).
  final int? tripMinutes;
}

/// The fare from the server quote. [discountKr] is 0 without a promotion.
class SetPickupFare {
  const SetPickupFare({
    required this.totalKr,
    this.discountKr = 0,
    this.promotionPercent,
    this.walletKr = 0,
    this.currency = Money.defaultCurrency,
    this.quoteId,
    this.lockMeters = 0,
    this.cardHold,
    this.cardHoldAgain,
  });

  /// [cardHold] worked out again after the payment or credit changed.
  final Money? Function()? cardHoldAgain;

  /// Fable research M1 (contract.json#cardPayments.holdShown): the
  /// server's card hold for this fare's quote (`Quote.cardHold`, less what
  /// Movera credit pays; zero: nothing is held); null in
  /// a zone with card payments off. Shown above Confirm only for a card,
  /// Apple Pay or Google Pay.
  final Money? cardHold;

  /// PICKUP-CIRCLE-300 (owner 2026-12-14, contract.json#pickupLock.circle):
  /// the radius of this quote's circle (Quote.pickupLockMeters); 0 = off.
  final int lockMeters;

  /// v0.18.174 (contract.json#priceChangeAsk): the server quote this fare
  /// shows, when known; the booking sends it as `agreedQuoteId`.
  final String? quoteId;

  /// Amounts are whole units of [currency] (the pickup's zone, Q7).
  final double totalKr;
  final double discountKr;
  final int? promotionPercent;

  /// The part of the total taken first from the Movera Wallet balance of
  /// [currency] (Q8).
  final double walletKr;

  /// ISO-4217 code of every amount above.
  final String currency;

  double get remainderKr => totalKr - walletKr;

  /// The same split in minor units, for display: its parts add up to the
  /// total. Q8: the wallet part is the balance of the fare's currency.
  WalletSplit get split => WalletSplit.booked(
    totalMinor: Money.fromLegacyMajor(totalKr, currency).amountMinor,
    walletMinor: Money.fromLegacyMajor(walletKr, currency).amountMinor,
    currency: currency,
  );

  /// [major] in [currency], exact, as the fare is shown.
  String format(double major) =>
      formatMoney(Money.fromLegacyMajor(major, currency));
}

/// The payment line at the bottom of the sheet.
class SetPickupPayment {
  const SetPickupPayment({
    required this.brand,
    required this.name,
    required this.detail,
    this.newPrice = false,
  });

  final String brand;
  final String name;
  final String detail;

  /// The price shown was for the method before: it is asked again.
  final bool newPrice;
}

class SetPickupResult {
  const SetPickupResult({
    required this.position,
    required this.address,
    required this.bagLevel,
    this.fareTotalKr,
    this.fareQuoteId,
    this.hold,
    this.keptQuote = false,
    this.cardHoldShown,
  });

  /// Fable research M1: the card hold shown above Confirm when the rider
  /// confirmed (null: none shown: cash, or no server hold). A card booking
  /// sends it as `cardHoldShown`.
  final Money? cardHoldShown;

  /// PICKUP-CIRCLE-300: the pin rests inside the circle of the shown
  /// price's quote ([fareQuoteId]): book that quote at [position] (the
  /// server accepts a pickup moved within its circle at the same price).
  final bool keptQuote;

  /// The same pickup, priced again at the pin (kept quote refused).
  SetPickupResult withoutKeptQuote() => SetPickupResult(
    position: position,
    address: address,
    bagLevel: bagLevel,
    fareTotalKr: fareTotalKr,
    fareQuoteId: fareQuoteId,
    hold: hold,
    cardHoldShown: cardHoldShown,
  );

  /// v0.18.174: the quote of the total shown at Confirm, when known.
  final String? fareQuoteId;

  /// Set pickup still on screen (opened with `holdOnConfirm`): the caller
  /// replaces or closes it once the ride is booked or refused.
  final SetPickupHold? hold;

  final LatLng position;
  final String address;

  /// The total Set pickup showed when the rider confirmed, so the caller
  /// can tell when the price it is about to book differs from it.
  final double? fareTotalKr;

  /// 0 = no bags, 1 = 1–2 bags, 2 = 3 or more.
  final int bagLevel;
}
