// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: the time and payment pickers and their refusal boxes.
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRidePickers on _SelectRideState {
  Future<void> _chooseLater({DateTime? initial}) async {
    await _withParkedMap(() async {
      if (!mounted) return;
      final when = await ScheduleDateTimeSelector.choose(
        context,
        initial: initial,
        tripMinutes: _tripMinutes(),
        timeZone: _pickupSchedule.timeZone,
        horizonDays: _pickupSchedule.horizonDays,
        freeChangeBeforeMin:
            _zoneConfig?.freeChangeBeforeMin ??
            RiderAppConfig.defaultFreeChangeBeforeMin,
      );
      if (when == null || !mounted) return;
      // Only the time here; the pickup is set once, on Set pickup after
      // Schedule.
      setState(() => _selection.scheduleFor(when));
      if (!_bookingInFlight) _requoteForBookingMode();
    });
  }

  /// R1: mode or time changed: the server prices the list for that mode.
  void _requoteForBookingMode() {
    if (!_selection.takeBookingModeRequote()) return;
    unawaited(_loadQuotes());
  }

  Future<void> _showBookingPicker() async {
    if (_bookingInFlight) return;
    if (widget.lockBookingMode) {
      await _chooseLater();
      return;
    }
    var chooseLaterAfterClose = false;
    await MoveraSheet.show<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            decoration: riderSheetGround(radius: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _SelectRideState._line,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.l10n.whenDoYouWantToRide,
                    style: _text(20, weight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 12),
                _sheetChoice(
                  icon: RiderIconSpot(
                    RiderDrawing.bolt.asset,
                    box: 24,
                    size: 30,
                  ),
                  title: context.l10n.bookNow,
                  subtitle: context.l10n.bookNowBody,
                  selected: _selection.bookingMode == BookingMode.now,
                  onTap: () {
                    setState(() => _selection.setBookingMode(BookingMode.now));
                    _requoteForBookingMode();
                    Navigator.pop(sheetContext);
                  },
                ),
                _sheetChoice(
                  icon: const LaterCalendarIcon(size: 20, box: 24),
                  title: context.l10n.bookForLater,
                  subtitle: context.l10n.bookForLaterBody,
                  selected: _selection.bookingMode == BookingMode.scheduled,
                  onTap: () {
                    chooseLaterAfterClose = true;
                    Navigator.pop(sheetContext);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chooseLaterAfterClose && mounted) {
      await _chooseLater();
    }
  }

  /// The method of a booked ride changes through the switch of a ride under
  /// way (its page, its Confirm button, the bank check): saved on the server
  /// at once. True: this is such a ride.
  Future<bool> _changeBookedPayment() async {
    final id = widget.editingReservationId;
    if (id == null || !_reservations.serverBacked) return false;
    final booked = _reservations.byId(id);
    if (booked == null) return false;
    await _payOpening.run(
      context,
      load: pay_switch.loadLibrary,
      open: (opened) => _openBookedPayment(id, booked, opened),
    );
    return true;
  }

  Future<void> _openBookedPayment(
    String id,
    Reservation booked,
    VoidCallback opened,
  ) async {
    final method = RidePaymentMethod(
      label: booked.paymentMethod,
      id: booked.paymentBrand,
    );
    try {
      final before = method.value;
      await pay_switch.changeRidePayment(
        context,
        onOpen: opened,
        tripId: id,
        method: method,
        price: Money.fromLegacyMajor(booked.payPrice, booked.currency),
        pickupLat: booked.pickup.lat,
        pickupLng: booked.pickup.lng,
        offers: LaterRideMethods.offers,
      );
      if (method.value != before) await _reservations.refresh(now: true);
      if (!mounted) return;
      setState(() {
        _selection.bookedPayment = method.value;
        _selection.selectPaymentNamed(method.value);
      });
    } finally {
      method.dispose();
    }
  }

  /// The method of the profile just switched to; one this ride does not
  /// offer: the ride keeps its own, as the Payment page does.
  void _useProfileMethod(String? brand) {
    final index = _selection.payments().indexWhere((p) => p.brand == brand);
    _selection.selectPayment(index < 0 ? _selection.selectedPayment : index);
  }

  /// A booked ride being changed keeps the profile it was booked with: there
  /// the button opens the ride's payment, as the line does.
  bool get _profileSwitches =>
      widget.editingReservationId == null || !_reservations.serverBacked;

  Future<void> _showPaymentPicker() async {
    if (await _changeBookedPayment() || !mounted) return;
    // Payment screens D-2 (pictures 3a / 3b / 3c / 4a / Ac / Ad): the
    // "Payment" screen; the per-ride wallet-first switch as before.
    final brand = await PaymentScreenPage.open(
      context,
      controller: appPaymentScreenController(
        shownBalance: () async => shownBalanceOf(
          balance: _selection.walletBalance,
          currency: _selection.walletCurrency,
          owed: _selection.walletOwed,
        ),
        ride: () => rideMethodsOf(_selection),
        rideZoneId: () => servedZoneIdOf(_zoneConfig),
        // D-V: the TRIP zone's config (read only).
        vouchersAvailable: () async => _zoneConfig?.vouchersEnabled == true,
      ),
      walletFirst: _selection.useWalletFirst,
      onWalletFirstChanged: (value) {
        if (!mounted) return;
        setState(() => _selection.useWalletFirst = value);
      },
      // D-3: after a card is added or removed the ride reads its cards again
      // (its public loadSavedCards), so the sheet lists the new card.
      onAddPaymentMethod: () async {
        // The ride keeps its method by brand: a new or removed card shifts
        // the list the ride's choice points into.
        final before = _selection.selectedPaymentItem()?.brand;
        final changed = await openAppAddPaymentMethod(context);
        if (changed) await _selection.loadSavedCards();
        keepRideMethod(_selection, before);
        // Choose a ride shows the ride's method as it is now.
        if (mounted) setState(() {});
        return changed;
      },
      // D-V: after a credited code the ride reads its wallet balance again.
      onAddVoucher: () => openAppVoucherSheet(
        context,
        onCredited: () async {
          await _loadWalletBalance();
          if (mounted) setState(() {});
        },
      ),
      receipts: appReceiptsSection(),
    );
    if (!mounted) return;
    // The page may have switched the profile or changed its method: the
    // button and the line change in one frame.
    if (RideProfileChip.enabled()) await _profile.read();
    if (brand == null || !mounted) return;
    final index = _selection.payments().indexWhere((p) => p.brand == brand);
    if (index < 0) return;
    setState(() => _selection.selectPayment(index));
  }

  /// v0.18.10 `finish.paymentMethods.booking`: the server refused the
  /// trip's payment method. A box says why (`texts[reason]`), cash is
  /// chosen when it is taken, and the payment choice opens.
  Future<void> _paymentMethodRefused(String reason) async {
    final l10n = context.l10n;
    // L-PAY-REFUSAL-WORDS: "coming soon" names Pay in car only where the
    // zone offers it; a removed card is said plainly.
    final text = PaymentRefusal.text(
      l10n,
      reason,
      payInCarOffered: _selection.payments().any((p) => p.brand == 'cash'),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('payment-method-refused'),
        semanticLabel: text,
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.gotIt),
          ),
        ],
      ),
    );
    if (!mounted) return;
    // L-PAY-REFUSAL-WORDS: a removed card leaves the choice first.
    if (PaymentRefusal.readsCardsAgain(reason)) {
      await _selection.loadSavedCards();
      if (!mounted) return;
      setState(() {});
    }
    // v0.18.227: an older server's business_profile_card_only refused Pay
    // in car itself (and a removed card); the rider picks (no loop).
    if (PaymentRefusal.choosesPayInCar(reason)) {
      setState(() => _selection.selectPaymentByBrand('cash'));
    }
    await _showPaymentPicker();
  }

  /// J10 (contract v0.18.84 `debtModel.maxRiderDebt`): a cash booking
  /// refused with `rider_debt_above_max`. Nothing was booked; the box says
  /// what is owed (the server's amount), then the payment choice opens.
  Future<void> _riderDebtAboveMax(String text) async {
    final l10n = context.l10n;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('rider-debt-above-max'),
        semanticLabel: text,
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.gotIt),
          ),
        ],
      ),
    );
    if (!mounted) return;
    await _showPaymentPicker();
  }
}
