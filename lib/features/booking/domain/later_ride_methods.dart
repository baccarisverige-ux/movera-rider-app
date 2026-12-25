import 'package:flutter/foundation.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// The ONE place that says which payment methods a ride booked for later
/// offers, at its booking and when it is changed. A method that is not
/// offered here is simply not listed (as one the zone does not have).
///
/// Decision 2026-12-22: only Pay in car. A card is held days ahead and held
/// again before the pickup without the rider; the server's repairs for a
/// refused card, the bank's question and a new price must be live first.
/// The booking itself already sends every method right (tripPaymentFields):
/// then [_cards] (and, once proven, [_wallets]) becomes true.
abstract final class LaterRideMethods {
  /// The rider's saved cards (and the methods held as a card).
  static const bool _cards = false;

  /// Apple Pay and Google Pay.
  static const bool _wallets = false;

  /// Tests only: the methods as if they were on.
  @visibleForTesting
  static bool debugAllOn = false;

  static bool offers(String brand) {
    if (brand == 'cash') return true;
    if (debugAllOn) return true;
    if (walletWireOf(brand) != null) return _wallets;
    if (brand == 'cards' || brand.startsWith('card:') || isAppMethod(brand)) {
      return _cards;
    }
    return false;
  }
}
