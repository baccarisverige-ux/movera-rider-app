part of 'set_pickup_page.dart';

/// Fable research M1 (contract.json#cardPayments.holdShown, PSD2 art. 75):
/// the amount held on the rider's card, directly above Confirm, before she
/// confirms. Only for a card, Apple Pay or Google Pay, and only when the
/// shown fare's quote carries the server's cardHold; it follows the fare
/// (a new price at a moved pin) and the payment chosen on this screen.
extension _SetPickupCardHold on _SetPickupPageState {
  /// The hold shown above Confirm now: null when none is, zero when Movera
  /// credit covers the whole price.
  Money? get _cardHoldShown => CardHold.shownFor(
    _payment.brand,
    _fare.cardHold,
    creditPaysAll: _fare.split.paidByWallet,
  );

  /// Owner 2026-12-23 (decision 182): the line is not on this screen, at an
  /// airport or anywhere else (only on the old sheet behind the flag). So no
  /// amount is told to the server as seen. One thing is: when the wallet
  /// covers the whole price the screen says "Nothing more to pay", and 0 is
  /// told. If the wallet's money is gone meanwhile, the server then refuses
  /// instead of holding it on the card without a question.
  Money? get _cardHoldOnScreen =>
      SetPickupPage.optionA && !_fare.split.paidByWallet
      ? null
      : _cardHoldShown;

  /// The line, or nothing at all (the sheet's tree is unchanged without it).
  List<Widget> _cardHoldLine() {
    final hold = _cardHoldShown;
    // Not while the price is being updated or could not be: the hold of a
    // price the rider does not see is never shown.
    if (hold == null || _requoting || _requoteFailed) {
      return const [];
    }
    return [
      CardHoldNotice(
        hold: hold,
        padding: const EdgeInsets.only(bottom: 10, left: 2, right: 2),
        style: moveraFont(
          fontSize: 13.5,
          color: const Color(0xFF48484A),
          height: 1.3,
        ),
      ),
    ];
  }
}
