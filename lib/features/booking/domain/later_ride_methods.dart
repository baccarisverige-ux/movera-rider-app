import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// The ONE place that says which payment methods a ride booked for later
/// offers, at its booking and when it is changed. A method that is not
/// offered here is simply not listed (as one the zone does not have).
///
/// Its card is held days ahead and held again before the pickup, without the
/// rider. A method is offered only once that is proven to work with it, also
/// when the bank wants the rider ("Confirm your card").
abstract final class LaterRideMethods {
  /// The rider's saved cards.
  static bool cards = true;

  /// Apple Pay and Google Pay: not yet (Fable 2026-12-22).
  static bool wallets = false;

  static bool offers(String brand) {
    if (brand == 'cash' || brand == 'wallet') return true;
    if (walletWireOf(brand) != null) return wallets;
    if (brand == 'cards' || brand.startsWith('card:')) return cards;
    // Klarna and the like: held as a card.
    return isAppMethod(brand) && cards;
  }
}
