part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

// The v0.18.186 upgrade-while-searching offer and the cancel flow of
// [FindingDrivers] (Rule 25 split, no behaviour change).
extension _FindingDriversUpgradeCancel on _FindingDriversState {
  /// Bug 2026-11-30: pay in the car by the method id, never the label.
  /// W2 switch: the ride's current method (after a switch too).
  bool get _payInCar => _payment.value == 'cash';

  /// v0.18.191 (owner 2026-11-30 "Also can show at any Time when try to
  /// cancel"): opening the cancel sheet asks for the offer at once
  /// (`context: cancel_sheet`), whatever the upgrade step's timing.
  Future<void> _upgradeForCancelSheet() async {
    if (!_payInCar || _upgradeOff || _upgradeAsking) return;
    final current = _upgrade;
    if (current != null &&
        (current.isRaise || current.secondsLeft(DateTime.now()) > 0)) {
      return;
    }
    _upgradeAsking = true;
    Map<String, dynamic>? json;
    try {
      json = await _match
          .fetchUpgradeQuote(cancelSheet: true)
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
    } finally {
      _upgradeAsking = false;
    }
    if (!mounted || json == null) return;
    setState(() => _upgrade = UpgradeQuote.fromJson(json!));
  }

  Future<void> _refreshUpgrade() async {
    if (_upgradeAsking || _upgradeOff || _leaving || !mounted) return;
    if (!_payInCar) return;
    final now = DateTime.now();
    final current = _upgrade;
    if (current != null && (current.isRaise || current.secondsLeft(now) > 0)) {
      return;
    }
    if (now.isBefore(_upgradeNextTry)) return;
    _upgradeAsking = true;
    Duration? wait;
    final json = await _match.fetchUpgradeQuote(retryAfter: (d) => wait = d);
    _upgradeAsking = false;
    if (!mounted) return;
    final quote = json == null ? null : UpgradeQuote.fromJson(json);
    _upgradeNextTry = DateTime.now().add(wait ?? const Duration(seconds: 30));
    // The server's own "not yet" time: the popup never shows before it.
    if (wait != null) _upgradeAvailableAt = DateTime.now().add(wait!);
    if (json == null && wait == null) _upgradeOff = current == null;
    setState(() => _upgrade = quote);
    unawaited(_maybeShowUpgradePopup(quote));
  }

  /// v0.18.191 (contract.json#cancelFreeAnyTime.popup; owner 2026-11-30
  /// mockup v3 "Yes, build"): the first in-search offer of this search
  /// floats over the map for the server's seconds (default 25), with one
  /// soft sound if the zone wants it; it closes by itself.
  ///
  /// Bug 2026-11-30: only an in-search quote that carries the popup data
  /// (the cancel sheet's never does), only once the server's upgrade step
  /// time is reached ([_upgradeAvailableAt] from its "not yet" answer), and
  /// once per trip id, also after a restart ([UpgradePopupMemory]).
  Future<void> _maybeShowUpgradePopup(UpgradeQuote? quote) async {
    final seconds = quote?.popupSeconds;
    if (_popupShown ||
        RiderModeration.noRideChanges ||
        quote == null ||
        quote.isRaise ||
        seconds == null) {
      return;
    }
    final availableAt = _upgradeAvailableAt;
    if (availableAt != null && DateTime.now().isBefore(availableAt)) return;
    final tripId = (_match.ownedRideId ?? AppScope.instance.ride.rideId ?? '')
        .trim();
    _popupShown = true;
    if (tripId.isNotEmpty && await UpgradePopupMemory.shownFor(tripId)) {
      return;
    }
    if (!mounted || _leaving) return;
    if (tripId.isNotEmpty) unawaited(UpgradePopupMemory.markShown(tripId));
    _popupSeconds = seconds;
    setState(() {
      _popupUntil = DateTime.now().add(Duration(seconds: seconds));
      _sheetAway = true;
    });
    _popupTimer?.cancel();
    _popupTimer = Timer(Duration(seconds: seconds), _closeUpgradePopup);
    if (quote.popupSound) unawaited(AppTones.playUpgradeOffer());
    _fitRoute();
  }

  void _closeUpgradePopup() {
    _popupTimer?.cancel();
    _popupTimer = null;
    if (!mounted || _popupUntil == null) return;
    setState(() => _popupUntil = null);
    _fitRoute();
  }

  /// "Byt": confirm (mockup c), then the switch; a price that ran out shows
  /// the new one, a driver who accepted first keeps the ride as it is.
  Future<void> _switchUpgrade(BuildContext sheetContext) async {
    // PROMOTIONS price (0.18.213): counted from what the rider pays.
    final quote = _upgrade?.paying(_match.moveraDiscountMinor);
    if (quote == null || quote.isRaise || quote.fare == null) return;
    final ok = await showUpgradeConfirmSheet(
      sheetContext,
      quote: quote,
      fromName: upgradeCategoryName(quote.fromCategoryId),
      toName: upgradeCategoryName(quote.toCategoryId!),
      currentFare: Money(
        quote.fare!.amountMinor - quote.difference!.amountMinor,
        quote.fare!.currency,
      ),
      paymentName: _payName.name,
      paymentNames: _payName,
    );
    if (!ok || !mounted) return;
    final result = await _match.confirmUpgrade(quote.upgradeQuoteId!);
    if (!mounted) return;
    switch (result) {
      case UpgradeConfirmed():
        setState(() => _upgrade = null);
        _upgradeOff = true;
      case UpgradeExpired(:final fresh):
        setState(
          () => _upgrade = fresh == null ? null : UpgradeQuote.fromJson(fresh),
        );
        _showCancelNotice(context.l10n.scUpgradeExpired);
      case UpgradeTooLate():
        _showCancelNotice(context.l10n.scUpgradeTooLate);
      case UpgradeFailed():
        _showCancelNotice(context.l10n.routeCouldNotReach);
    }
  }

  /// A kept cancel was not sent because it costs more than the rider was
  /// shown: the cancel question again, with the fee of now. Only on the
  /// open app; what happened in the background is asked on the return.
  Future<void> _askCancelAgain() async {
    final id = (_match.ownedRideId ?? AppScope.instance.ride.rideId)?.trim();
    if (id == null || id.isEmpty || !ActiveRideController.appIsOpen) return;
    if (_leaving) return;
    final ask = await ActiveRideController(api: _match.api).askCancelAgain(id);
    if (!mounted || ask == null) return;
    // The question is open already: its answer reads the fee again.
    if (_cancelSheetOpen || _leaving) return;
    final preview = ask.preview;
    // Not known what it costs: nothing to ask with. Nothing is sent or kept.
    if (preview == null) {
      return _showCancelNotice(context.l10n.routeCouldNotReach);
    }
    _match.askCancelWith(preview);
    await _confirmCancel(feeRead: true);
  }

  /// Cancel-first (CODE-3): Cancel request commits the cancel once the
  /// server confirms it — History archived, snapshot cleared. The optional
  /// reason picked on the sheet goes with the cancel (A 6b). Offline the
  /// request waits in the outbox and the search shows "Cancelling…" until
  /// the server answers (RC-03). If the server says a driver already accepted (RIDE-4), nothing is
  /// cancelled and the deferred match moves the rider on to Waiting.
  ///
  /// [late]: the plain word Cancel of a long search asks in its own small
  /// question, without reasons (decision 243), with today's upgrade as one
  /// line (decision 246).
  ///
  /// [feeRead]: a booked ride's fee was read for this question already.
  Future<void> _confirmCancel({bool late = false, bool feeRead = false}) async {
    if (_leaving || _cancelSheetOpen) return;
    if (_match.matchCount > 0) {
      _drainDeferredNavigation();
      return;
    }
    _cancelSheetOpen = true;
    Future<SearchCancelResult>? request;
    // Side by side: a slow line holds the question back for one limit, not
    // for two.
    await Future.wait([
      if (!feeRead) _match.readBookedCancelFee(),
      if (!late) _upgradeForCancelSheet(),
    ]);
    if (!mounted) {
      _cancelSheetOpen = false;
      return;
    }
    if (late) _cancelReason.value = null;
    RouteChangeEntry? change;
    final feeShown = _bookedCancelFee();
    var feeRose = false;
    final upgrade = _upgrade?.paying(_match.moveraDiscountMinor);
    Future<bool> commit() async {
      // The free time ended while the sheet was open: nothing is sent, the
      // question comes again with the fee of now.
      final now = _bookedCancelFee();
      if (request == null &&
          now != null &&
          now.isPositive &&
          (feeShown == null || now.amountMinor > feeShown.amountMinor)) {
        feeRose = true;
        return false;
      }
      // A long search's cancel says "waited too long", as the step's "stop"
      // did on the server (owner decision 24).
      final result = await (request ??= _match.cancelSearch(
        reasonId: late
            ? CancellationReason.waitTooLong.id
            : _cancelReason.value,
        feeShown: feeShown,
      ));
      return _isCommitted(result);
    }

    if (late) {
      // The question is there at once; the offer comes into it when the
      // server has answered (the buttons stay where they are).
      final offer = ValueNotifier<UpgradeQuote?>(upgrade);
      unawaited(
        _upgradeForCancelSheet().then((_) {
          if (!mounted) return;
          offer.value = _upgrade?.paying(_match.moveraDiscountMinor);
        }),
      );
      await showLateCancelQuestion(
        context,
        // Never "free" when the server has not said so for a booked ride.
        note:
            _bookedCancelNote() ??
            (_match.cancelHasFee
                ? context.l10n.stillLooking
                : context.l10n.lateCancelBody),
        driverMatched: _driverMatched,
        commit: commit,
        offer: offer,
        categoryName: upgradeCategoryName,
        onSwitch: () => unawaited(_switchUpgrade(context)),
      );
    } else {
      await showCancelSearchSheet(
        context,
        takingLonger: _match.isDelayed,
        driverMatched: _driverMatched,
        feeNote: _bookedCancelNote(),
        reasonOut: _cancelReason,
        publishedReasons: _zoneConfig?.cancelReasons.map((r) => r.code),
        upgradeCard:
            upgrade == null ||
                RiderModeration.noRideChanges ||
                upgrade.isRaise ||
                upgrade.secondsLeft(DateTime.now()) == 0
            ? null
            : Builder(
                builder: (sheetContext) => UpgradeCountdownCard(
                  quote: upgrade,
                  categoryName: upgradeCategoryName(upgrade.toCategoryId!),
                  // Owner 2026-11-30: no count-down on the cancel sheet.
                  showCountdown: false,
                  onSwitch: () {
                    Navigator.pop(sheetContext, false);
                    unawaited(_switchUpgrade(context));
                  },
                ),
              ),
        // Owner 2026-11-30: "Pickup point is incorrect" offers the existing
        // pickup change (route screen, pickup field) instead of the cancel.
        onAdjustPickup: _match.matchCount == 0 && !RiderModeration.noRideChanges
            ? () => change = RouteChangeEntry.pickup
            : null,
        // Decision 302: "Wrong address" the same way, as the three dots do.
        onChangeDestination: RiderModeration.noRideChanges
            ? null
            : () => change = RouteChangeEntry.destination,
        // A booked ride without the server's preview: nothing says free.
        free: !_match.cancelHasFee,
        commit: commit,
      );
    }
    final entry = change;
    if (entry != null && request == null && mounted) {
      _cancelSheetOpen = false;
      await _changeRoute(null, entry);
      return;
    }
    if (feeRose && request == null && mounted) {
      _cancelSheetOpen = false;
      return _confirmCancel(late: late);
    }
    // A system back can close the sheet while the request is still out;
    // the server's answer decides, not the sheet.
    SearchCancelResult? result;
    try {
      result = request == null ? null : await request;
    } catch (_) {
      // rider-u98: a failed request must not leave the sheet marked open,
      // which would hold every later navigation back.
      result = SearchCancelResult.unsent;
    }
    if (!mounted) {
      _cancelSheetOpen = false;
      return;
    }
    if (result != null && _isCommitted(result)) {
      await _finishCommittedCancel();
      return;
    }
    _cancelSheetOpen = false;
    if (result == SearchCancelResult.queued) {
      // RC-03: offline. Nothing is cancelled yet; the search shows
      // "Cancelling…" until the server confirms it or a driver accepted.
      setState(() {});
      _showCancelNotice(context.l10n.cancelOfflineQueued);
    } else if (result == SearchCancelResult.driverAccepted) {
      _showCancelNotice(context.l10n.driverAlreadyAccepted);
    } else if (result == SearchCancelResult.rejected) {
      _showCancelNotice(context.l10n.cancelNoLonger);
    } else if (result == SearchCancelResult.unsent) {
      _showCancelNotice(context.l10n.routeCouldNotReach);
    } else if (result == SearchCancelResult.feeRose) {
      return _askCancelAgain();
    } else if (result == SearchCancelResult.stale) {
      // R-O2 (owner's words): the trip changed just before the tap.
      _showCancelNotice(rideJustChangedMessage);
    } else if (_matchedPending || _match.matchCount > 0) {
      _showCancelNotice(context.l10n.driverAccepted);
    }
    _drainDeferredNavigation();
  }

  /// v0.18.152 (contract.json#bookedRideSeen.searchSeen.riderApp): a booked
  /// ride being searched cancels by the booked rules — the server's
  /// preview line ("Cancelling now costs …" under 1 h before the pickup);
  /// without a preview no line at all, never "free". A live search: none.
  String? _bookedCancelNote() {
    if (!_match.cancelHasFee) return null;
    final preview = _match.cancelPreview;
    if (preview == null) return null;
    return cancelPreviewNote(preview, FindingDrivers.cancelFeeClock()).text;
  }

  /// The fee [_bookedCancelNote] names, by the server's preview.
  Money? _bookedCancelFee() => _match.cancelHasFee
      ? _match.cancelPreview?.at(FindingDrivers.cancelFeeClock()).fee
      : null;

  /// The end sheet's line: what the server charged, else what it said a
  /// booked ride's cancel costs. A live search is free.
  String? _cancelledFee() {
    final said = riderCancelFeeText(_match.cancelOutcome);
    if (said != null) return said;
    if (!_match.cancelHasFee) return context.l10n.cancelledNoFee;
    final now = _match.cancelPreview?.at(FindingDrivers.cancelFeeClock());
    if (now == null) return null;
    return riderCancelFeeText(
      RiderCancelOutcomeFee(
        fee: now.fee,
        kind: now.kind == CancelPreviewKind.noShow
            ? CancelFeeKind.noShow
            : CancelFeeKind.cancel,
      ),
    );
  }

  static bool _isCommitted(SearchCancelResult result) =>
      result == SearchCancelResult.confirmed;

  Future<void> _finishCommittedCancel() async {
    // The ride is over; nothing deferred may navigate from here on.
    _leaving = true;
    unawaited(UpgradePopupMemory.clear());
    _terminalPending = null;
    _matchedPending = false;
    setState(() {});
    // v0.18.186 (contract.json#cancelScreens, mockup d): the reasons are on
    // the cancel sheet itself, so no why-sheet is shown here, and the picked
    // one went with the cancel (A 6b): nothing more is sent.
    // Mockup e: "Resan är avbokad · Ingen avgift" with Beställ igen.
    final again = await showRideCancelledSheet(
      context,
      route:
          '${_pickupAddress.split(',').first} → ${widget.destinationAddress.split(',').first}',
      fee: _cancelledFee(),
    );
    if (!mounted) return;
    RideNavigator.home(context);
    if (again) {
      final pickupAddress = _pickupAddress;
      final pickupPosition = _pickupPosition;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = moveraNavigatorKey.currentState;
        if (nav == null) return;
        final context = nav.context;
        unawaited(
          pushCategories<void>(
            context,
            SelectRide(
              pickupAddress: pickupAddress,
              destinationAddress: widget.destinationAddress,
              pickupPosition: pickupPosition,
              destinationPosition: widget.destinationPosition,
              preferredCategoryId: AppScope.instance.ride.bookedCategoryId,
            ),
            settings: const RouteSettings(name: AppRoutes.selectRide),
          ),
        );
      });
    }
  }

  void _showCancelNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }
}
