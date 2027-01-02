part of 'waiting_for_driver.dart';

extension _WaitingStages on _WaitingForDriverState {
  void _drainStageNavigation() {
    if (!mounted ||
        _leaving ||
        _completedOpened ||
        _modalHandoffInProgress ||
        !_routeIsCurrent) {
      return;
    }
    final status = _pendingStageStatus;
    if (status == null) return;
    _pendingStageStatus = null;

    if (status.isTerminal && !status.isCompletedSurface) {
      unawaited(_handleExternalTerminal(status));
      return;
    }
    if (status.isCompletedSurface) {
      unawaited(_openCompleted(status));
    }
  }

  void _maybeOpenCompleted() {
    if (!mounted || _completedOpened) return;
    final status = _tracking.status;
    if (!status.isCompletedSurface) return;
    _queueStageNavigation(status);
  }

  /// The trip to ask for again, or null when its category or payment is not
  /// known (an old snapshot): then only "Back to Home" is offered. After a
  /// driver's end it starts where the car stopped ([carStop]); after a
  /// no-show at the same pickup.
  _SearchAgainTrip? _searchAgainTrip(GeoPoint? carStop) {
    final session = AppScope.instance.ride;
    final categoryId =
        _tracking.categoryId ?? widget.categoryId ?? session.bookedCategoryId;
    final paymentMethodId = _payment.rebookBrand(session.bookedPaymentMethodId);
    if (categoryId == null || paymentMethodId == null) return null;
    return _SearchAgainTrip(
      categoryId: categoryId,
      paymentMethodId: paymentMethodId,
      pickupAddress: carStop == null ? _pickupAddress : '',
      pickup: carStop == null
          ? _pickupPosition
          : LatLng(carStop.latitude, carStop.longitude),
      destinationAddress: _destinationAddress,
      destination: _destinationPosition,
      stops: List<RouteStop>.from(_stops),
      // PROMOTIONS price: what the rider saw for this trip (the fare less
      // its Movera discount), so the new price is compared like with like.
      fare: Money.fromLegacyMajor(
        TripDiscount.payMajor(_farePrice, _discountMinor, widget.currency),
        widget.currency,
      ),
      hadDiscount: _discountMinor > 0,
    );
  }

  /// Books [trip] again as a new ride, priced again (a different price is
  /// asked first, as after "No driver found"), and opens the search.
  Future<_SearchAgain> _searchAgain(_SearchAgainTrip trip) async {
    final booking = widget.booking ?? BookingController();
    // The method now: the rider may have picked another after a refusal.
    final brand = _payment.rebookBrand(trip.paymentMethodId)!;
    final navigator =
        moveraNavigatorKey.currentState ??
        Navigator.of(context, rootNavigator: true);
    try {
      final pickupAddress = await bookingPickupAddress(
        label: trip.pickupAddress,
        position: trip.pickup,
        reverse: (p) => AppScope.instance.geocoding.reverse(
          GeoPoint(p.latitude, p.longitude),
        ),
      );
      // PROMOTIONS price (0.18.213): prices are compared like with like,
      // what the rider pays ([trip.fare] is the ended trip's fare less its
      // discount; a quote's total less its applied discount). A discount
      // that is gone is a rise the rider is asked about.
      final categoryName = rebookCategoryName(_rideType, trip.categoryId);
      var shown = trip.fare;
      var offerEnded = false;
      late RideQuote quote;
      late Money searchPrice;
      late String rideId;
      booking:
      while (true) {
        quote = await booking.freshQuote(
          rideType: trip.categoryId,
          pickupAddress: pickupAddress,
          destinationAddress: trip.destinationAddress,
          pickupLat: trip.pickup.latitude,
          pickupLng: trip.pickup.longitude,
          destinationLat: trip.destination.latitude,
          destinationLng: trip.destination.longitude,
          stops: trip.stops,
          paymentMethod: brand,
        );
        final next = Money(quote.payMinor, quote.currency);
        if (!mounted) return _SearchAgain.home;
        // v0.18.174: only a rise is asked; a drop searches at the lower
        // price.
        var priceAccepted = priceChangeNeedsAsk(shown, next);
        if (priceAccepted &&
            !offerEnded &&
            offerLostByMethod(
              hadDiscount: trip.hadDiscount,
              quote: quote,
              brand: brand,
            )) {
          MoveraToast.show(context, context.l10n.promotionOfferMethod);
        }
        if (priceAccepted &&
            !await showRebookPriceDialog(
              context,
              shown: shown,
              next: next,
              categoryName: categoryName,
            )) {
          return _SearchAgain.home;
        }
        // v0.18.174 (contract.json#priceChangeAsk): the booking names the
        // quote the rider saw; a 409 price_changed_ask shows the server's
        // price in the v8 popup and a yes sends it again with
        // priceAccepted.
        searchPrice = Money(quote.totalMinor, quote.currency);
        // v0.18.174: the quote whose price the rider SAW: the popup's after
        // a yes, else the one this trip was booked on.
        final seenQuoteId = priceAccepted
            ? quote.id
            : AppScope.instance.ride.bookedQuoteId;
        // The same payment steps as Book now: the Apple Pay / Google Pay
        // sheet with the new price, the bank's check, a refused card.
        final payments = searchAgainPayment(
          booking,
          brand: brand,
          pickup: trip.pickup,
          isMounted: () => mounted,
        );
        var price = next;
        for (var priceAsk = 0; ; priceAsk++) {
          try {
            final result = await payments.book(
              amount: price,
              sheetLabel: L10n.current.walletSheetLabel,
              post: () => booking.submitFinding(
                pickupAddress: pickupAddress,
                destinationAddress: trip.destinationAddress,
                pickupLat: trip.pickup.latitude,
                pickupLng: trip.pickup.longitude,
                destinationLat: trip.destination.latitude,
                destinationLng: trip.destination.longitude,
                rideType: trip.categoryId,
                price: Money(quote.totalMinor, quote.currency).major,
                quoteId: quote.id,
                quoteSignedPayload: quote.signedPayload,
                quoteExpiresAt: quote.expiresAt,
                quoteTotalMinor: quote.totalMinor,
                quoteCurrency: quote.currency,
                paymentMethod: brand,
                rideTypeLabel: _rideType,
                paymentMethodLabel: _payment.label,
                notes: widget.notes,
                stops: trip.stops,
                // J10 (v0.18.84 debtModel.walletSwitch): on while the rider
                // owes.
                useWalletFirst:
                    _walletMinor > 0 ||
                    RiderOutstanding.current.value.inCurrency(quote.currency) !=
                        null,
                walletAmountMinor: _walletMinor,
                agreedQuoteId: seenQuoteId,
                priceAccepted: priceAccepted,
              ),
            );
            if (result is BookingPaid) {
              rideId = result.rideId;
              break booking;
            }
            // Nothing was booked: the rider stays on the ended ride.
            if (!mounted) return _SearchAgain.home;
            await showSearchAgainPaymentStop(
              context,
              result,
              method: _payment,
              pickup: trip.pickup,
            );
            return _SearchAgain.stay;
          } catch (error) {
            // PROMOTIONS price (0.18.213): the quote's discount can no
            // longer be given. Nothing was booked: the rider is told, the
            // route is priced again and the new price asked (once).
            if (isDiscountNotAvailable(error) && !offerEnded && mounted) {
              offerEnded = true;
              shown = next;
              MoveraToast.show(context, context.l10n.promotionOfferEnded);
              continue booking;
            }
            if (priceAsk > 0 ||
                payments.bankChecked ||
                !isPriceChangedAsk(error) ||
                !mounted) {
              booking.clearCardCheck();
              rethrow;
            }
            // PROMOTIONS price: the server's fresh amount is a full total;
            // the rider is asked what they pay for this quote.
            final fresh = switch (priceChangedAskFresh(error)) {
              final Money asked => priceAskPay(
                asked,
                totalMinor: quote.totalMinor,
                offMinor: quote.appliedOffMinor,
                currency: quote.currency,
              ),
              null => next,
            };
            if (!await showRebookPriceDialog(
              context,
              shown: next,
              next: fresh,
              categoryName: categoryName,
            )) {
              return _SearchAgain.home;
            }
            priceAccepted = true;
            // Apple Pay / Google Pay asks again with this price.
            price = fresh;
            if (priceChangedAskFresh(error) case final asked?) {
              searchPrice = asked;
            }
          }
        }
      }
      // The new trip as the booking saved it: its fare and its own Movera
      // discount (none when the trip has no discount line).
      final saved = await RouteChangeController.storedRide();
      final booked = saved != null && saved.rideId == rideId ? saved : null;
      final finding = FindingDrivers(
        pickupAddress: pickupAddress,
        destinationAddress: trip.destinationAddress,
        pickupPosition: trip.pickup,
        destinationPosition: trip.destination,
        rideType: _rideType,
        price: booked?.price ?? searchPrice.major,
        moveraDiscountMinor: booked?.moveraDiscountMinor ?? 0,
        currency: searchPrice.currency,
        paymentMethod: _payment.label,
        paymentMethodId: _payment.isBrand ? _payment.value : null,
        walletAmountMinor: _walletMinor,
        notes: widget.notes,
        stops: trip.stops,
      );
      // The new search starts from Home, as a booking from Select ride does:
      // what this trip stacked above Home goes, and a trip restored at the
      // root after a reload gives the root back to the search.
      navigator.popUntil((route) => route.isFirst);
      final coordinator = RideRestoreCoordinator.instance;
      if (coordinator.showing != RestoredSurface.home &&
          coordinator.replaceRootSurface(finding, RestoredSurface.finding)) {
        return _SearchAgain.started;
      }
      SheetCoordinator.instance.open(RideSheet.finding);
      unawaited(
        navigator
            .push(
              RideStageTransition(
                finding,
                settings: const RouteSettings(name: AppRoutes.findingDriver),
              ),
            )
            .whenComplete(
              () => SheetCoordinator.instance.close(RideSheet.finding),
            ),
      );
      return _SearchAgain.started;
    } catch (error) {
      AppLog.warning('ride.search_again_failed', extra: {'error': '$error'});
      // One ride at a time: the ride going opens in place of this page.
      final going = BookingController.rideAlreadyGoing(error);
      if (going &&
          await RideRestoreCoordinator.instance.openRideGoing(told: true)) {
        return _SearchAgain.started;
      }
      if (mounted) {
        MoveraToast.show(
          context,
          // J10 (v0.18.84): pay in car paused while the rider owes at or
          // above the max (409 rider_debt_above_max); nothing was booked.
          RiderDebtRefusal.messageOf(error) ??
              (going
                  ? context.l10n.rideAlreadyGoing
                  : BookingController.mayHaveBooked(error)
                  ? context.l10n.bookingUncertain
                  : context.l10n.rebookFailed),
        );
      }
      return _SearchAgain.home;
    }
  }

  Future<void> _openCompleted(RideStatus status) async {
    if (!mounted || _leaving || _completedOpened) return;
    _completedOpened = true;
    final rideId = _rideId;

    final customCompleted = widget.onCompleted;
    if (customCompleted != null) {
      _tracking.dispose();
      await _parkMapForStageChange();
      if (!mounted) return;
      await customCompleted(context, status);
      return;
    }

    // Keep the live subscription through the navigation barrier. Payment and
    // rating events can arrive while the active map is parking; disposing the
    // tracker before that barrier creates a blind window and can strand the
    // completion UI at tripCompleted.
    // N9: the fare the server settled the trip at (the booked fare, or
    // less when the driver finished before the drop-off).
    // G33: what the rider pays the driver in the car (finish.cashToCollect).
    await _ride.markCompleted(
      status,
      charged: _tracking.fare,
      cardOffMinor: _tracking.cardOffMinor,
      cashToCollect: _tracking.cashToCollect,
      finishedEarly: _tracking.finishedEarly,
    );
    if (!mounted) return;
    await _parkMapForStageChange();
    if (!mounted) return;
    final trackedStatus = _tracking.status;
    final completionStatus = trackedStatus.isCompletedSurface
        ? trackedStatus
        : status;
    final completed = RideCompleted(
      status: completionStatus,
      rideId: rideId,
      realtime: widget.realtime,
      showConnectionBanner: widget.realtime == null,
    );
    final navigator = Navigator.of(context);

    // A cold restore renders Waiting inside RideRestoreGate on the Navigator
    // root. Replacing that route would dispose the gate, so Done could no
    // longer reveal Home. Swap only the gate child in that topology.
    if (!navigator.canPop()) {
      final coordinator = RideRestoreCoordinator.instance;
      if (coordinator.replaceRootSurface(completed, RestoredSurface.complete)) {
        return;
      }
    }

    // Normal Book Now has Home/Finding underneath Waiting, so replacement is
    // correct here and avoids keeping the active-ride route in the stack.
    navigator.pushReplacement(
      RideStageTransition(
        completed,
        settings: const RouteSettings(name: AppRoutes.rideCompleted),
      ),
    );
  }

  DateTime get _acceptedAt => _tracking.acceptedAt ?? _shownAt;

  /// The fee line shown before the rider confirms a cancel (contract
  /// v0.3.0 §5), from the shared calculator and the rider config. Null when
  /// on board (that is end-early: the distance driven) or when no rule
  /// applies.
  ///
  /// On the real server every question reads the fee as it opens: [ask] when
  /// it was read already, [again] for the same question's answer (the clock
  /// only; the cancel itself reads once more before it goes).
  Future<String?> _cancelFeeNote({
    CancelPreview? ask,
    bool again = false,
  }) async {
    _cancelFeeChargedNow = false;
    _cancelFeeShown = null;
    if (_isInTrip) {
      // UI-01: end-early. The amount is the server's (the trip's `fare`
      // once it ends); the receipt that follows shows it.
      return context.l10n.bookedPriceWholeTrip(
        formatMoney(Money.fromLegacyMajor(_price, widget.currency)),
      );
    }
    final asked = _rideId?.trim() ?? '';
    if (_ride.api.contractWire &&
        widget.cancelFeeNote == null &&
        asked.isNotEmpty) {
      final cost = ask == null && !again
          ? await readCancelCost(_ride.api, asked)
          : null;
      if (!mounted) return null;
      final read = ask ?? cost?.preview;
      if (read != null) return _previewNote(_tracking.cancelPreview = read);
      // Not read, or not said by the trip: what the page knows, below. The
      // trip is read once for a question, its heading check with it.
      final free = cost?.headingFree;
      if (free != null &&
          !_tracking.booked &&
          (_tracking.status == RideStatus.driverAssigned ||
              _tracking.status == RideStatus.driverArriving)) {
        _tracking.headingFreeCancel = free;
      }
    }
    // Live 5+5 run 2: the check changes on the server's ETA tick with no
    // event that carries it, so the sheet reads the trip once as it opens
    // (a live trip on its way to the pickup only; no polling).
    final realtime = _realtime;
    final rideId = _rideId;
    if (!_ride.api.contractWire &&
        realtime is ApiRideRealtime &&
        rideId != null &&
        !_tracking.booked &&
        (_tracking.status == RideStatus.driverAssigned ||
            _tracking.status == RideStatus.driverArriving)) {
      final free = await realtime.readHeadingFreeCancel(rideId);
      if (!mounted) return null;
      if (free != null) _tracking.headingFreeCancel = free;
    }
    // v0.18.13 (deep re-check M5): the server waives the fee while the
    // driver is not heading to the pickup; the preview says so.
    if (_tracking.headingFreeCancel &&
        _tracking.status != RideStatus.driverWaiting) {
      return L10n.current.noFeeToCancel;
    }
    // v0.18.93 round 2 (contract.json#autoArrive.riderCancel, supervisor
    // M3; owner decisions/driver-g15.md:64 "if driver drive away from
    // pickup … if rider cancel he got no cancellation fee"): while the
    // server's waiting clock stands still the cancel is free, live or
    // booked.
    if (_tracking.status == RideStatus.driverWaiting &&
        _tracking.waitingAwaySince != null) {
      return L10n.current.noFeeToCancel;
    }
    final ownNote = widget.cancelFeeNote;
    if (ownNote != null) {
      try {
        return await ownNote();
      } catch (_) {
        return null;
      }
    }
    // v0.18.92 (BQ-M22, contract priceDisplay.cancelPreview): the server's
    // preview — feeNow, and from freeUntil on feeAfterFree with its kind;
    // a clock compare, never the app's own fee maths.
    final preview = _tracking.cancelPreview;
    if (preview != null && preview.feeNow.currency == widget.currency) {
      final now = WaitingForDriver.cancelFeeClock();
      // L-NOSHOW-65: a chained ride is free from the server's own
      // `chain.freeCancelAt`. The preview has no step for that moment, so
      // an earlier one still names a fee the server no longer charges.
      if (_tracking.chainCancelFree(now)) return L10n.current.noFeeToCancel;
      return _previewNote(preview);
    }
    // Supervisor MF1 (contract priceDisplay.cancelPreview.apps: "Absent → no
    // amount on the sheet, never a worked-out fee"; owner: the apps never
    // work money out): a real build without the server's preview (or with
    // one in another currency) shows no amount and no made-up free line.
    // Only the server's own chain fact (a queued or late chained trip
    // cancels free, chain.freeCancelAt) is still said.
    if (LiveDataOnly.on) {
      if (!_tracking.booked &&
          _tracking.chainCancelFree(WaitingForDriver.cancelFeeClock())) {
        return L10n.current.cancelFreeChained;
      }
      return L10n.current.cancelFeeNotShown;
    }
    // Demo builds only (no server): the note from the kept rules — the
    // trip's terms (booking snapshot), else the zone's published fee table
    // — never a built-in or another currency's fee.
    // v0.18.7: the trip's own terms (booking snapshot) first: the cancel
    // rule, and after the driver arrived the no-show fee when the zone's
    // switch is on (always free inside the free minutes after accept).
    final terms = _tracking.terms;
    if (terms != null && terms.currency == widget.currency) {
      return _termsCancelNote(terms);
    }
    try {
      final category = await _tripCategoryId();
      if (category == null) return null;
      // Q7: the fee rules of the trip's own zone, in its currency.
      final zone =
          RiderZones.byCurrency(widget.currency) ??
          RiderZones.at(_pickupPosition.latitude, _pickupPosition.longitude);
      final config = await AppScope.instance.riderConfig.forZone(zone.id);
      // Never a fee from another currency's rules.
      if (config.currency != widget.currency) return null;
      final preview = LiveCancelFeePreview.of(
        config,
        categoryId: category,
        fare: Money.fromLegacyMajor(_farePrice, widget.currency),
        acceptedAt: _acceptedAt,
        now: WaitingForDriver.cancelFeeClock(),
      );
      if (preview == null) return null;
      if (preview.fee.isPositive) {
        _cancelFeeChargedNow = true;
        _cancelFeeShown = preview.fee;
        return L10n.current.cancelCostsNow(formatMoney(preview.fee));
      }
      final left = preview.freeMinutesLeft;
      // rider-r4-18: past the window of a zero-fee rule it stays free.
      if (left == 0) return L10n.current.noFeeToCancel;
      return left == 1
          ? L10n.current.cancelFreeUnderMinute
          : L10n.current.cancelFreeMinutes('$left');
    } catch (_) {
      return null;
    }
  }

  /// The server's preview as the line, and its fee as the one shown.
  String _previewNote(CancelPreview preview) {
    final now = WaitingForDriver.cancelFeeClock();
    final note = cancelPreviewNote(preview, now);
    _cancelFeeChargedNow = note.charged;
    _cancelFeeShown = preview.at(now).fee;
    return note.text;
  }

  /// The cancel line from `TripProjection.terms` (v0.18.7
  /// `pickupWaiting.cancelAfterArrived`).
  String? _termsCancelNote(TripTerms terms) {
    final rule = terms.cancelRule;
    final now = WaitingForDriver.cancelFeeClock();
    final bookedPickupAt = _tracking.bookedPickupAt;
    if (_tracking.booked && bookedPickupAt != null) {
      return _bookedCancelNote(terms, bookedPickupAt, now);
    }
    // Fix job 5 (owner Q3 + Q5): a trip waiting behind the driver's current
    // one, or a late chained trip, cancels free.
    if (_tracking.chainCancelFree(now)) return L10n.current.cancelFreeChained;
    final elapsed = now.difference(_acceptedAt);
    final minutes = elapsed.isNegative ? 0 : elapsed.inMinutes;
    final fare = Money.fromLegacyMajor(_farePrice, widget.currency);
    final free = rule == null ? 0 : rule.freeMin;
    if (minutes < free) {
      final left = free - minutes;
      return left == 1
          ? L10n.current.cancelFreeUnderMinute
          : L10n.current.cancelFreeMinutes('$left');
    }
    var fee = rule == null
        ? Money(0, widget.currency)
        : CancelFeeCalculator.live(rule, fare, minutes);
    // Checker round 1: the no-show fee only once the free waiting is over
    // (`waiting.freeUntil`, the moment the driver could press no-show).
    final freeUntil =
        _tracking.waitingFreeUntil ??
        _tracking.waitingSince?.add(
          Duration(seconds: (terms.freeWaitMin * 60).round()),
        );
    if (_tracking.status == RideStatus.driverWaiting &&
        terms.cancelAfterArrivedIsNoShow &&
        terms.noShowFee.isPositive &&
        freeUntil != null &&
        !now.isBefore(freeUntil)) {
      fee = terms.noShowFee;
    }
    if (fee.isPositive) {
      _cancelFeeChargedNow = true;
      _cancelFeeShown = fee;
      return L10n.current.cancelCostsNow(formatMoney(fee));
    }
    return L10n.current.noFeeToCancel;
  }

  /// v0.18.51 §73 (bookedRide0_18_51.fees, owner "If rider cancel do
  /// booking fee"): a booked ride's cancel — also after the driver arrived
  /// — costs the booked-ride cancel fee from the trip's reservation cancel
  /// rule (terms.cancelRule: free while minutesBeforePickup >= freeMin),
  /// feeKind cancel; never the no-show fee.
  String _bookedCancelNote(TripTerms terms, DateTime pickupAt, DateTime now) {
    final rule = terms.cancelRule;
    if (rule == null) return L10n.current.noFeeToCancel;
    final fare = Money.fromLegacyMajor(_farePrice, widget.currency);
    // Minutes before the booked pickup time (negative once it has passed,
    // so after the driver arrived at or after it the rule's fee applies).
    final fee = CancelFeeCalculator.reservation(
      rule,
      fare,
      pickupAt.difference(now).inMinutes,
    );
    if (fee.isPositive) {
      _cancelFeeChargedNow = true;
      _cancelFeeShown = fee;
      return L10n.current.cancelCostsNow(formatMoney(fee));
    }
    return L10n.current.noFeeToCancel;
  }

  /// The trip summary after the rider ended the trip on board (UI-01),
  /// placed like the completion screen: replacing Waiting.
  void _openEndedEarlySummary(EndedEarlyTrip trip) {
    final summary = RideCompleted(
      status: RideStatus.cancelledByRider,
      rideId: trip.rideId,
      endedEarly: trip,
      persistOnDemandState: false,
      showConnectionBanner: false,
      onClose: (context) async {
        _ride.leaveEndedEarlySummary();
        RideNavigator.home(context);
      },
    );
    final navigator = Navigator.of(context);
    if (!navigator.canPop() &&
        RideRestoreCoordinator.instance.replaceRootSurface(
          summary,
          RestoredSurface.complete,
        )) {
      return;
    }
    navigator.pushReplacement(
      RideStageTransition(
        summary,
        settings: const RouteSettings(name: AppRoutes.rideCompleted),
      ),
    );
  }

  void _showCancelProblem(RideCancelOutcome result) {
    if (result == RideCancelOutcome.stale) {
      // X7: the trip changed under the cancel. Read it again; the rider
      // decides again from what it shows now (nothing is re-sent).
      final id = _rideId?.trim();
      if (id != null && id.isNotEmpty) {
        unawaited(
          _realtime.reconnectAndResync(id).catchError((Object error) {
            AppLog.warning(
              'ride.cancel.resync_failed',
              extra: {'rideId': id, 'error': error.toString()},
            );
          }),
        );
      }
    }
    final message = switch (result) {
      RideCancelOutcome.rejected => context.l10n.cancelNoLonger,
      // R-O2 (owner's words): the trip changed just before the tap.
      RideCancelOutcome.stale => rideJustChangedMessage,
      // rider-r5-21: neither sent nor queued; nothing will retry it.
      RideCancelOutcome.unsent ||
      RideCancelOutcome.feeRose => context.l10n.cancelFailedTryAgain,
      _ => context.l10n.cancelUnconfirmedOffline,
    };
    _retryNotice?.close();
    final notice = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
      ),
    );
    if (result != RideCancelOutcome.pendingRetry) return;
    _retryNotice = notice;
    unawaited(
      notice.closed.then((_) {
        if (identical(_retryNotice, notice)) _retryNotice = null;
      }),
    );
  }

  bool get _isInTrip => DriverEta.isInTrip(_tracking.status);

  /// The pickup can move until the driver is there; the destination and the
  /// stops can change until the trip ends.
  bool get _pickupEditable =>
      !RiderModeration.noRideChanges &&
      !_isInTrip &&
      _tracking.status != RideStatus.driverWaiting &&
      !_tracking.status.isTerminal;
  bool get _routeEditable =>
      !RiderModeration.noRideChanges &&
      widget.routeChangeSupported &&
      // v0.18.9: before boarding only when the zone allows it.
      (_isInTrip || _changeBeforePickup || !_serverPickupMove) &&
      !_tracking.status.isTerminal &&
      !_completedOpened;
}
