import 'package:flutter/foundation.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// The ONE place that says which payment methods a ride booked for later
/// offers, at its booking and when it is changed. A method that is not
/// offered here is simply not listed (as one the zone does not have).
///
/// Decision 2026-12-22: only Pay in car, until the server's repairs of the
/// card hold (a refused card, the bank's question, a new price) are there.
/// Owner 2026-12-24 (contract 0.18.278 `cardPayments.laterRides`: OPEN): the
/// saved cards, Apple Pay and Google Pay too, as for a ride now. To close
/// them again: [_cards] and [_wallets] to false. Klarna, Revolut Pay and Link
/// stay closed for a later ride.
abstract final class LaterRideMethods {
  /// The rider's saved cards.
  static const bool _cards = true;

  /// Apple Pay and Google Pay.
  static const bool _wallets = true;

  /// Tests only: the methods as if they were on.
  @visibleForTesting
  static bool debugAllOn = false;

  /// Tests only: the closed rule (only Pay in car), as if closed again.
  @visibleForTesting
  static bool debugClosed = false;

  static bool offers(String brand) {
    if (brand == 'cash') return true;
    if (debugClosed) return false;
    if (debugAllOn) return true;
    if (walletWireOf(brand) != null) return _wallets;
    return (brand == 'cards' || brand.startsWith('card:')) && _cards;
  }
}
