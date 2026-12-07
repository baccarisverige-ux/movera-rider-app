part of 'select_ride.dart';

// Choose your ride: the lines under a ride (debt, fee, wallet, payment, time).
// Moved out of select_ride_tiles.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideTileLines on _SelectRideState {
  /// Under the selected ride: what the wallet covers and what is left to
  /// pay. The list price itself stays the real fare.
  /// The rider has wallet money and wants it used, but it is in another
  /// currency than this trip: it is not used (no conversion).
  bool get _walletOtherCurrency =>
      _selection.useWalletFirst &&
      _selection.walletBalance > 0 &&
      !_selection.walletMatchesTrip &&
      _selection.walletEnabled;

  /// J10 (contract v0.18.84 `debtModel.quoteInfo`, owner Q-S5-5): the
  /// rider's debt from `Quote.walletDebt`, under the price and never in
  /// it ("added when you pay"); the server's amount as it is.
  Widget _quoteDebtLine(_RideOption ride, Money debt) => Padding(
    key: ValueKey('select-ride-quote-debt-${ride.id}'),
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      context.l10n.quoteDebtLine(formatMoney(debt)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: _text(12, color: _SelectRideState._muted),
    ),
  );

  /// Live sweep 2026-11-02 M-1: the old unpaid fee inside this price
  /// (`fareLines.outstanding_fee`, a server before J8), or null.
  Money? _outstandingFeeOf(_RideOption ride) =>
      _selection.unpaidFeeFor(ride.id);

  Widget _outstandingFeeLine(_RideOption ride, Money fee) => Padding(
    key: ValueKey('select-ride-outstanding-fee-${ride.id}'),
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      // Owner 2026-11-07 (item 12): one short line.
      context.l10n.priceUnpaidFeeShort(formatMoneyShort(fee)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: _text(12, color: _SelectRideState._muted),
    ),
  );

  Widget _walletCurrencyNote() => Padding(
    key: const ValueKey('select-ride-wallet-currency-note'),
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      context.l10n.walletWrongCurrency(
        _selection.walletCurrency,
        _selection.currency,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: _text(12, color: _SelectRideState._muted),
    ),
  );

  Widget _walletLine(double price) {
    final split = _selection.walletSplitFor(
      _selection.moneyOf(price).amountMinor,
    );
    const green = Color(0xFF079A60);
    return Padding(
      key: const ValueKey('select-ride-wallet-line'),
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_outlined,
            size: 13,
            color: green,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fix job 5 (v0.18.33, owner Q6): the per-ride switch is on.
                // B1 (finder 2026-11-07): both wallet lines wrap instead of
                // ending in "…": at 320-390 px in fr/sv the amount the rider
                // pays was cut off. The tile grows only when it is selected
                // and uses the wallet.
                Text(
                  context.l10n.walletUsedFirst,
                  key: const ValueKey('select-ride-wallet-used-first'),
                  style: _text(12, weight: FontWeight.w600, color: green),
                ),
                split.paidByWallet
                    ? Text(
                        context.l10n.paidByWallet,
                        style: _text(12, weight: FontWeight.w600, color: green),
                      )
                    : Text(
                        context.l10n.walletSplit(
                          split.walletLabel,
                          split.remainderLabel,
                        ),
                        key: const ValueKey('select-ride-wallet-split'),
                        style: _text(12, weight: FontWeight.w500, color: green),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _paymentButton() {
    final item = _selection.selectedPaymentItem();
    final method = item == null
        ? _PaymentOption(brand: 'cash', name: context.l10n.payCash, detail: '')
        : _PaymentOption(
            brand: item.brand,
            name: item.name,
            detail: item.detail,
          );
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const ValueKey('select-ride-payment'),
        // rider-u189: Set pickup changes the method of a booking under way.
        onTap: _bookingInFlight ? null : _showPaymentPicker,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: [
              const SizedBox(width: 4),
              // Owner 2026-11-19: on this row only, pay in car shows the
              // picture S2 (banknote, card and phone), with no tile behind it.
              method.brand == 'cash'
                  ? _payInCarPicture()
                  : _brandMark(method.brand),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            paymentNameFor(method.brand, method.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // v38: 16 pt regular.
                            style: _text(16, weight: FontWeight.w400),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      paymentDetailFor(method.brand, method.detail),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // v38: 12 pt grey.
                      style: _text(
                        12,
                        weight: FontWeight.w400,
                        color: _v38Grey,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: _SelectRideState._ink,
                size: 22,
              ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetChoice({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _SelectRideState._accentSoft : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? _SelectRideState._accent : _SelectRideState._line,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: _SelectRideState._ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: _text(16, weight: FontWeight.w600)),
                  Text(
                    subtitle,
                    style: _text(13, color: _SelectRideState._muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The line under the ride name. Job 7 idea 3 (owner 2026-12-05): with a
  /// pickup ETA for a ride now, the plain arrival clock and then the green
  /// "• 5 min" pill (EtaPill); otherwise today's text. The clock gives way
  /// first on a narrow row; screen readers hear plain words.
  Widget _timeLine(_RideOption ride) {
    // RIDER-CHOOSE-RIDE-V38 step 2: the meta line's 14 pt grey.
    final style = _text(
      14,
      color: _v38Grey,
      weight: FontWeight.w400,
      height: 20 / 14,
    );
    // A spent quote's ETA is never a pill (Fable 2026-12-05). The tile's
    // price read (priceFor) already drops a spent quote earlier in this
    // build; this does not lean on that order.
    final fresh = _selection.quoteIsFresh(ride.id);
    // v0.18.204 (contract.json#livePickupEta; Fable live ETA step 4): a live
    // reading replaces the quote's minute (no flip-flop rule in the poller);
    // live with no free car: today's text, no pill. Never on a booked ride.
    final liveView = _scheduledPickup == null && fresh
        ? _liveEta.viewFor(ride.id)
        : null;
    final pickup = _scheduledPickup == null && fresh
        ? (liveView != null ? liveView.minutes : _pickupMinutes(ride))
        : null;
    final arrival = pickup == null
        ? null
        : _arrivalFor(ride, pickupMinutes: pickup);
    if (pickup == null || arrival == null) {
      return Text(
        _timesFor(ride),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final l10n = context.l10n;
    return Semantics(
      label: '${l10n.arriveBy(arrival)}, ${l10n.etaPickupInMin('$pickup')}',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pill = EtaPill(
            key: ValueKey('eta-pill-${ride.id}'),
            text: l10n.durMin('$pickup'),
            style: style,
            // v0.18.204: live and younger than staleAfterSeconds pulses.
            live: liveView?.live ?? false,
            pulse: _livePulse,
          );
          final pillWidth = EtaPill.widthOf(
            context,
            l10n.durMin('$pickup'),
            style,
          );
          // The pill keeps its size while it fits; the clock gives way
          // first (it truncates, then goes). Only a row too narrow for the
          // pill alone scales the pill down; the row never widens.
          if (pillWidth > constraints.maxWidth) {
            return Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: pill,
              ),
            );
          }
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  arrival,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: style,
                ),
              ),
              const SizedBox(width: 6),
              pill,
            ],
          );
        },
      ),
    );
  }
}
