import 'package:flutter/foundation.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// The ONE place that says which payment methods a ride booked for later
/// offers, at its booking and when it is changed. A method that is not
/// offered here is simply not listed (as one the zone does not have).
///
/// RULE MONEY (contract 0.18.279 `cardPayments.laterRides`): only Pay in car
/// until the owner opens it, as on the server. The saved cards, Apple Pay and
/// Google Pay are built and ready: [_cards] and [_wallets]. Klarna, Revolut
/// Pay and Link stay closed for a later ride.
abstract final class LaterRideMethods {
  /// The rider's saved cards.
  static const bool _cards = false;

  /// Apple Pay and Google Pay.
  static const bool _wallets = false;

  /// Tests only: the methods as if they were on.
  @visibleForTesting
  static bool debugAllOn = false;

  /// Tests only: cards, Apple Pay and Google Pay as if the owner had opened
  /// them.
  @visibleForTesting
  static bool debugOpened = false;

  static bool offers(String brand) {
    if (brand == 'cash') return true;
    if (debugAllOn) return true;
    if (walletWireOf(brand) != null) return _wallets || debugOpened;
    return (brand == 'cards' || brand.startsWith('card:')) &&
        (_cards || debugOpened);
  }
}
