part of 'select_ride.dart';

// Choose your ride: the lines under a ride (debt, fee, wallet, payment, time).
// Moved out of select_ride_tiles.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideTileLines on _SelectRideState {
  /// WALLET-HOOK-R: the part of the chosen ride taken from the Movera
  /// balance (minor units), or null when none is (flag OFF, no ride, no
  /// balance or a debt, another currency, the rider's switch OFF).
  int? _payInCarWalletMinor() {
    if (!_selection.walletPayInCarOnly || !_selection.walletMatchesTrip) {
      return null;
    }
    final ride = _selectedRideOrNull;
    if (ride == null) return null;
    final cash = WalletRideCash.of(
      fareMinor: _selection.moneyOf(_priceFor(ride)).amountMinor,
      balanceMinor: Money.fromLegacyMajor(
        _selection.walletBalance,
        _selection.walletCurrency,
      ).amountMinor,
      useBalance: walletRideChoice.useBalance,
    );
    return cash.walletMinor > 0 ? cash.walletMinor : null;
  }

  /// WALLET-HOOK-R: Wallet & Payments as a half sheet over Choose a ride;
  /// the balance is read again when it closes (a voucher may have added
  /// money).
  Future<void> _showWalletSheet() async {
    await showWalletAndPaymentsSheet(
      context,
      flags: _selection.flags,
      wallet: AppScope.instance.walletController.forCurrency(
        _selection.currency,
      ),
      rideChoice: walletRideChoice,
      vouchers: AppScope.instance.vouchers,
    );
    if (mounted) unawaited(_loadWalletBalance());
  }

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
    // CHOOSE-RIDE-REDESIGN 5 (Rule D): pay in car shows the Personal
    // switch, "Personal" / "Pay in car" / "With cash, card or digital
    // wallet". Other methods (hidden at launch) keep their row.
    if (method.brand == 'cash') return _payInCarRowC();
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

  /// CHOOSE-RIDE-REDESIGN 5, pay row C: the profile switch (Personal only
  /// at launch; Business behind `FeatureFlags.enableBusinessProfile`), a
  /// small blue "Personal", "Pay in car" (16 pt w500 black) and the sub-line
  /// (14 pt regular black). Tap keeps today's action (the pay sheet).
  Widget _payInCarRowC() {
    final l10n = context.l10n;
    final r5 = _r5;
    if (!r5.profileLoaded) {
      r5.profileLoaded = true;
      unawaited(
        RideProfileChoice.load().then((business) {
          if (!mounted || r5.business == business) return;
          // ignore: invalid_use_of_protected_member
          setState(() => r5.business = business);
        }),
      );
    }
    final showBusiness = AppScope.instance.flags.businessProfile;
    final business = showBusiness && r5.business;
    // Exact-v2 mockup: a card 63 tall, radius 13, the switch 12 in; "Pay
    // in car" 17, the sub-line 15 grey. Owner (pay row C): light blue ONLY
    // for Business; Personal is a very light grey card.
    return AnimatedContainer(
      key: const ValueKey('select-ride-pay-card'),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : RideProfileSwitch.glide,
      // Owner (pay-row-options.png, option A "No card"): Personal is the
      // row on white with one thin light line above it; Business keeps the
      // light blue card.
      decoration: business
          ? BoxDecoration(
              color: _v38PayTint,
              borderRadius: BorderRadius.circular(13),
            )
          : const BoxDecoration(color: Colors.white),
      // Drawn over the row (no layout): the footer keeps its 142 pt.
      foregroundDecoration: business
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: _v38Divider)),
            ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          key: const ValueKey('select-ride-payment'),
          // rider-u189: Set pickup changes the method of a booking under way.
          // WALLET-HOOK-R (owner 2026-12-09): with the pay-in-car wallet flag
          // the tap opens Wallet & Payments as a half sheet; OFF = today.
          onTap: _bookingInFlight
              ? null
              : _selection.walletPayInCarOnly
              ? _showWalletSheet
              : _showPaymentPicker,
          borderRadius: BorderRadius.circular(13),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 63),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  RideProfileSwitch(
                    business: business,
                    showBusiness: showBusiness,
                    onChanged: (value) {
                      // ignore: invalid_use_of_protected_member
                      setState(() => r5.business = value);
                      unawaited(RideProfileChoice.save(value));
                    },
                  ),
                  const SizedBox(width: 6), // final-set-v2.png: texts at x 110
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          business
                              ? l10n.rideProfileBusiness
                              : l10n.rideProfilePersonal,
                          key: const ValueKey('select-ride-pay-profile'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _v38RowText(
                            10.5, // final-set-v2.png: 10.5 / 15.7 / 12.5
                            weight: FontWeight.w500,
                            color: _v38Blue,
                            height: 1.2,
                          ),
                        ),
                        Text(
                          paymentNameFor('cash', l10n.payCash),
                          key: const ValueKey('select-ride-pay-name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _v38RowText(
                            15.7,
                            weight: FontWeight.w400,
                            height: 1.2,
                          ),
                        ),
                        // WALLET-HOOK-R (plan WALLET-STEPS-S2 b3): "Wallet −X"
                        // while the Movera balance is used on this ride.
                        ListenableBuilder(
                          listenable: walletRideChoice,
                          builder: (context, _) {
                            final walletMinor = _payInCarWalletMinor();
                            if (walletMinor != null) {
                              return Text(
                                l10n.payInCarWalletUsed(
                                  formatMoney(
                                    Money(walletMinor, _selection.currency),
                                  ),
                                ),
                                key: const ValueKey('select-ride-pay-wallet'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _v38RowText(12.5, height: 1.2),
                              );
                            }
                            return Text(
                              // Q4 owner wording (sv/fr to confirm).
                              l10n.payInCarSubline,
                              key: const ValueKey('select-ride-pay-subline'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _v38RowText(
                                12.5,
                                color: _v38Grey,
                                height: 1.2,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: _SelectRideState._ink,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ),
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

  /// RIDER-CHOOSE-RIDE-V38 (Fable fix 2): the one place that decides what
  /// a row's time shows; the text and the turning circle both read it.
  /// Scheduled: the pickup time. Busy, a spent quote, live with no free
  /// car or no minutes at all: none (the circle). Otherwise the live
  /// reading's minutes when there is one, else the quote's.
  _RowTime _rowTimeFor(_RideOption ride) {
    if (_scheduledPickup != null) return _RowTime.scheduled(_timesFor(ride));
    if (_busyFor(ride)) return const _RowTime.none(busy: true);
    // A spent quote's ETA is never shown (Fable 2026-12-05).
    if (!_selection.quoteIsFresh(ride.id)) {
      return const _RowTime.none(busy: false);
    }
    // v0.18.204 (contract.json#livePickupEta): a live reading replaces the
    // quote's minute; live with no free car: none.
    final liveView = _liveEta.viewFor(ride.id);
    final pickup = liveView != null ? liveView.minutes : _pickupMinutes(ride);
    if (pickup == null) return const _RowTime.none(busy: false);
    return _RowTime.minutes(pickup, _arrivalFor(ride, pickupMinutes: pickup));
  }

  /// The line under the ride name: grey "12:39 · 6 min" (arrival clock ·
  /// pickup minutes, CHOOSE-RIDE-REDESIGN 2), or the scheduled pickup
  /// time; screen readers hear plain words.
  Widget _timeLine(_RideOption ride, _RowTime time) {
    // Exact-v2 mockup: line 2 is 16 pt Regular BLACK on a 22 pt line.
    final style = _v38RowText(
      16,
      color: _v38Price,
      weight: FontWeight.w400,
      height: _v38LineBox / 16,
    );
    final pickup = time.minutes;
    if (pickup == null) {
      return Text(
        time.scheduled ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final l10n = context.l10n;
    final arrival = time.arrival;
    return Semantics(
      label: arrival == null
          ? l10n.etaPickupInMin('$pickup')
          : '${l10n.arriveBy(arrival)}, ${l10n.etaPickupInMin('$pickup')}',
      excludeSemantics: true,
      // CHOOSE-RIDE-REDESIGN 2: "12:39 · 6 min" = the arrival clock, then
      // the minutes as their own text (the live ETA changes only it);
      // "6 min" alone when the trip time is not known (never a made-up
      // clock).
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minutes = Text(
            l10n.durMin('$pickup'),
            key: ValueKey('select-ride-minutes-${ride.id}'),
            maxLines: 1,
            softWrap: false,
            style: style,
          );
          final prefix = _clockPrefix(arrival, pickup);
          // Narrow screens, large text: the clock goes first; the minutes
          // then shrink, never cut and never past the row.
          final fits =
              prefix != null &&
              _lineWidth('$prefix${l10n.durMin('$pickup')}', style) <=
                  constraints.maxWidth;
          return FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (fits)
                  Text(
                    prefix,
                    key: ValueKey('select-ride-arrival-${ride.id}'),
                    maxLines: 1,
                    softWrap: false,
                    style: style,
                  ),
                minutes,
              ],
            ),
          );
        },
      ),
    );
  }

  /// The laid-out width of [text] at [style] on one line.
  double _lineWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// "12:39 · " of "12:39 · 6 min" (rideRowArrivalAndMinutes without its
  /// minutes), or null with no arrival clock.
  String? _clockPrefix(String? arrival, int pickup) {
    if (arrival == null) return null;
    final l10n = context.l10n;
    final full = l10n.rideRowArrivalAndMinutes(arrival, pickup);
    final minutes = l10n.durMin('$pickup');
    return full.endsWith(minutes)
        ? full.substring(0, full.length - minutes.length)
        : '$arrival · ';
  }
}

/// What a row's time shows ([_SelectRideTileLines._rowTimeFor]).
@immutable
class _RowTime {
  const _RowTime.minutes(int this.minutes, this.arrival)
    : scheduled = null,
      busy = false;
  const _RowTime.none({required this.busy})
    : minutes = null,
      arrival = null,
      scheduled = null;
  const _RowTime.scheduled(String this.scheduled)
    : minutes = null,
      arrival = null,
      busy = false;

  /// "N min" (a ride now).
  final int? minutes;

  /// The arrival clock for screen readers, when the trip time is known.
  final String? arrival;

  /// The scheduled ride's time text.
  final String? scheduled;

  /// No time because the category is busy.
  final bool busy;

  /// The turning circle shows.
  bool get none => minutes == null && scheduled == null;
}
