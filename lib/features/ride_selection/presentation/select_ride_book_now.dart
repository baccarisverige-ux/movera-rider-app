part of 'select_ride.dart';

/// W3: one platform-pay check record per Choose a ride.
final Expando<PlatformPayCheck> _platformPayChecks = Expando<PlatformPayCheck>(
  'platformPayChecks',
);

extension _SelectRideBookNow on _SelectRideState {
  /// W3 (Fable M2, S1-S3): offers Apple Pay (iPhone) / Google Pay
  /// (Android) only when the trip zone's public key came and the phone's
  /// wallet is set up (BookingController.walletPayAvailable). Run after
  /// every zone config load: the first, a zone or currency change and a
  /// moved pickup in another zone. Hidden until then. Only the newest check
  /// sets Stripe's key or the row.
  Future<void> _checkPlatformPay(String zoneId) async {
    final checks = _platformPayChecks[this] ??= PlatformPayCheck();
    // Keyed by the pickup's zone in the device list (what a zone change or
    // a moved pin is compared with); the request names the config's zone.
    final generation = checks.start(
      RiderZones.at(_pickupPosition.latitude, _pickupPosition.longitude).id,
    );
    final method = Theme.of(context).platform == TargetPlatform.android
        ? 'google_pay'
        : 'apple_pay';
    bool ready;
    try {
      ready = await (widget.booking ?? BookingController()).walletPayAvailable(
        method: method,
        zoneId: zoneId,
        isCurrent: () => mounted && checks.mayConfigureStripe(generation),
      );
    } catch (_) {
      ready = false;
    }
    if (!mounted || !checks.isCurrent(generation)) return;
    if (checks.sheetOpen) {
      // F1: ended while the sheet was open (Stripe's key untouched): asked
      // again before the next sheet.
      checks.reset();
      return;
    }
    checks.finish(generation, ready);
    // ignore: invalid_use_of_protected_member
    setState(() => _selection.setPlatformPayReady(ready));
  }

  /// F1 (Fable): the sheet opens only when the newest check has finished,
  /// was for the pin's current zone and said ready. Otherwise the zone
  /// config and the check are awaited once more.
  Future<bool> _platformPayReadyForPin() async {
    String zone() =>
        RiderZones.at(_pickupPosition.latitude, _pickupPosition.longitude).id;
    if (_platformPayChecks[this]?.readyFor(zone()) == true) return true;
    await _loadZoneConfig();
    return mounted && _platformPayChecks[this]?.readyFor(zone()) == true;
  }

  /// W3 (Fable S3): the zone config failed or was empty: the wallet row is
  /// hidden and the next zone load asks again.
  void _platformPayUnknown() {
    (_platformPayChecks[this] ??= PlatformPayCheck()).reset();
    // ignore: invalid_use_of_protected_member
    setState(() => _selection.setPlatformPayReady(false));
  }

  /// W3 (Fable S1): the pickup pin moved: another zone asks again.
  void _platformPayAfterPinMove() {
    final zone = RiderZones.at(
      _pickupPosition.latitude,
      _pickupPosition.longitude,
    ).id;
    final checks = _platformPayChecks[this];
    if (checks == null || checks.zoneChanged(zone)) {
      unawaited(_loadZoneConfig());
    }
  }

  void _bookNow() {
    final selected = _selectedRideOrNull;
    if (selected == null) {
      _releaseBookingLock();
      return;
    }
    final quote = _selection.quoteForBooking(selected.id);
    if (quote == null ||
        _selection.authoritativePriceFor(selected.id) == null ||
        !quote.bookable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.fareChangedRefreshing)),
      );
      _releaseBookingLock();
      unawaited(_loadQuotes());
      return;
    }
    final paymentItem = _selection.selectedPaymentItem();
    if (paymentItem == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.noPaymentMethod)));
      _releaseBookingLock();
      return;
    }
    var payment = _PaymentOption(
      brand: paymentItem.brand,
      name: paymentItem.name,
      detail: paymentItem.detail,
    );
    _withParkedMap(() async {
      try {
        if (!mounted) return;
        if (FindingDriverController.active != null) return;
        // A card needs to be saved first: Add card opens before Set pickup
        // and the new card becomes the chosen method.
        if (payment.brand == 'cards' && !_selection.hasSavedCard) {
          final card = await _addCardFirst();
          if (card == null || !mounted) return;
          payment = _PaymentOption(
            brand: card.methodBrand,
            name: card.displayName,
            detail: context.l10n.cardExpires(card.expiryLabel),
          );
        }
        // Set pickup every time; the current location is preselected.
        _pinQuote = null;
        _pinQuoteAdopted = false;
        // Owner decision "Confirm and search" (2026-11-07): Set pickup
        // stays, its button spinning, while the pickup is priced and the
        // ride booked; Finding then replaces it. Every other way out
        // closes it first, as its Confirm did, so messages show on Choose
        // your ride as before.
        final spot = await _openSetPickup(selected, holdOnConfirm: true);
        if (!mounted) {
          await spot?.hold?.close();
          return;
        }
        if (spot == null) {
          // The pin's price belongs to a point the rider did not confirm.
          if (_pinQuoteAdopted) unawaited(_loadQuotes());
          return;
        }
        final hold = spot.hold;
        try {
          await _bookConfirmedPickup(selected, spot, payment, hold);
        } finally {
          await hold?.close();
        }
      } finally {
        _releaseBookingLock();
      }
    });
  }

  /// Books [selected] from the pickup confirmed on Set pickup ([spot]).
  /// [hold] is Set pickup, still on screen: Finding replaces it.
  Future<void> _bookConfirmedPickup(
    _RideOption selected,
    SetPickupResult spot,
    _PaymentOption chosenPayment,
    SetPickupHold? hold, {
    // W2: the same booking again (pickup-circle refusal): keep its pm_.
    bool sameBooking = false,
  }) async {
    var payment = chosenPayment;
    _pickupAddress = spot.address;
    _pickupPosition = spot.position;
    _platformPayAfterPinMove();
    _roadRoutePoints = null;
    unawaited(_refreshRoadRoute());
    _pickupConfirmed = true;
    _notes = _notes.withBagLevel(spot.bagLevel);
    final chosen = _selection.selectedPaymentItem();
    if (chosen != null) {
      payment = _PaymentOption(
        brand: chosen.brand,
        name: chosen.name,
        detail: chosen.detail,
      );
    }
    // rider-r3-6: the generic Card row picked on Set pickup needs a
    // saved card too, as it does before Set pickup.
    if (payment.brand == 'cards' && !_selection.hasSavedCard) {
      final card = await _addCardFirst();
      if (card == null || !mounted) return;
      payment = _PaymentOption(
        brand: card.methodBrand,
        name: card.displayName,
        detail: context.l10n.cardExpires(card.expiryLabel),
      );
    }

    // Book the price Set pickup showed, not the one from before it.
    // PICKUP-CIRCLE-300 (owner 2026-12-14): a pin inside the shown quote's
    // circle books that same quote at the pin (no new price, no call).
    var bookable = spot.keptQuote
        ? _keptQuoteAt(selected, spot) ?? await _quoteAfterPickup(selected)
        : await _quoteAfterPickup(selected);
    if (!mounted) return;
    var shown = spot.fareTotalKr;
    // v0.18.174: the rider said yes to a higher price in the popup.
    var priceAccepted = false;
    // v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
    // rider SAW (Set pickup's, then the one a yes was given to); it is sent
    // as agreedQuoteId, never simply the quote being booked.
    var seenQuoteId = spot.fareQuoteId;
    // Fable research M1 (contract.json#cardPayments.holdShown): the card
    // hold the rider saw above Confirm (then in the popup she said yes
    // to); sent as cardHoldShown, so the server never holds more.
    var holdShown = spot.cardHoldShown;
    // v0.18.174 (owner 2026-11-28): only a RISE is asked; a drop or the
    // same price books silently at the fresh (lower) price.
    while (bookable != null &&
        shown != null &&
        // PROMOTIONS price: like with like, what the rider pays.
        priceChangeNeedsAsk(
          _selection.moneyOf(shown),
          Money(bookable.quote.payMinor, bookable.quote.currency),
        )) {
      final newHold = CardHold.shownFor(
        payment.brand,
        bookable.quote.cardHold,
        creditPaysAll: _selection
            .walletSplitFor(bookable.quote.payMinor)
            .paidByWallet,
      );
      if (!await _acceptNewPrice(
        shown,
        _quotePay(bookable.quote),
        selected,
        hold: newHold,
      )) {
        if (!mounted) return;
        // ignore: invalid_use_of_protected_member
        setState(() {});
        // rider-79: the other categories are priced from the confirmed
        // pickup too.
        unawaited(_loadQuotes());
        return;
      }
      if (!mounted) return;
      priceAccepted = true;
      seenQuoteId = bookable.quote.id;
      holdShown = newHold;
      // rider-u190: the dialog has no time limit. A quote that ran out
      // while it was open is priced again; a new price is asked again.
      shown = _quotePay(bookable.quote);
      bookable = await _quoteAfterPickup(selected);
      if (!mounted) return;
    }
    if (bookable == null) {
      await hold?.close();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.priceUnavailableRefreshing)),
      );
      unawaited(_loadQuotes());
      return;
    }
    final quote = bookable.quote;
    final authoritativePrice = bookable.price;
    if (_walletCannotPay(authoritativePrice)) return;
    // The wallet part the rider was shown travels with the booking.
    final walletSplit = _selection.walletSplitFor(quote.totalMinor);

    final stops = await _routeStops();
    if (!mounted) return;

    late String rideId;
    // v0.18.174 (contract.json#priceChangeAsk): the booking names the quote
    // the rider saw; a server that books a higher one answers 409
    // price_changed_ask, the v8 popup shows the server's price and a yes
    // sends it again with priceAccepted (asked once; a second 409 fails).
    // D-4a: one booking controller for the first request and the repeat
    // after a bank check; Set pickup shows D15 for card / Apple / Google Pay
    // (a pay-in-car or wallet-only booking is as before).
    final booking = widget.booking ?? BookingController();
    final cardRefusal = CardBookingRefusal();
    // A bank check never outlives its booking: each booking starts clean.
    if (sameBooking) {
      booking.clearCardCheckKeepingWalletPaymentMethod();
    } else {
      booking.clearCardCheck();
    }
    // W2 (contract.json#walletSheet, owner Q1 2026-12-19): Apple Pay /
    // Google Pay: Set pickup dims and zooms out, the phone's sheet rises
    // with "Pay {walletSheet.label} {price}" (the ride price, never the
    // hold), then POST with its pm_. One sheet per booking flow. No
    // agreement sheet (walletAgreement.required false; WalletAgreementStep
    // and its sheet stay unused, Rule 21).
    final wallet = walletWireOf(payment.brand);
    for (var priceAsk = 0; ; priceAsk++) {
      try {
        final sheetAmount = Money(quote.payMinor, quote.currency);
        // Fable M1: a kept pm_ only for this same booking (amount, currency,
        // younger than the reuse window); otherwise a new sheet.
        if (wallet != null &&
            !booking.walletPaymentMethodFits(wallet, sheetAmount)) {
          await hold?.startSearching();
          // F1: the wallet must be ready for THIS pin's zone; if not, no
          // sheet: Set pickup closes and the payment choice opens (the
          // method is never switched silently).
          if (!await _platformPayReadyForPin()) {
            booking.clearCardCheck();
            await hold?.close();
            if (mounted) await _showPaymentPicker();
            return;
          }
          if (!mounted) {
            booking.clearCardCheck();
            await hold?.close();
            return;
          }
          final checks = _platformPayChecks[this]!..sheetOpen = true;
          final ({String? paymentMethodId, bool cancelled}) answer;
          try {
            answer = await booking.walletSheet(
              amount: sheetAmount,
              label: context.l10n.walletSheetLabel,
            );
          } finally {
            checks.sheetOpen = false;
          }
          final pm = answer.paymentMethodId;
          if (!mounted || pm == null) {
            // Closed by the rider (or the screen went): nothing sent, no
            // text, the method unchanged. Failed / not available: D15.
            booking.clearCardCheck();
            if (!mounted || answer.cancelled) {
              await hold?.close();
              return;
            }
            final choice =
                await hold?.showDeclined(payment.name) ?? DeclinedChoice.close;
            await hold?.close();
            if (mounted && choice == DeclinedChoice.changeMethod) {
              await _showPaymentPicker();
            }
            return;
          }
          booking.useWalletSheetPaymentMethod(wallet, pm, sheetAmount);
        }
        // Owner 2026-12-21: a card hold has no screen of its own: the map
        // zooms out as on main, the hold is not delayed.
        if (CardHold.paysByCard(payment.brand)) {
          await hold?.startSearching(waitForZoom: false);
        }
        rideId = await booking.submitFinding(
          stops: stops,
          pickupAddress: _pickupAddress,
          destinationAddress: widget.destinationAddress,
          pickupLat: _pickupPosition.latitude,
          pickupLng: _pickupPosition.longitude,
          destinationLat: widget.destinationPosition.latitude,
          destinationLng: widget.destinationPosition.longitude,
          rideType: selected.id,
          price: authoritativePrice,
          paymentMethod: payment.brand,
          quoteId: quote.id,
          quoteSignedPayload: quote.signedPayload,
          quoteExpiresAt: quote.expiresAt,
          quoteTotalMinor: quote.totalMinor,
          quoteCurrency: quote.currency,
          rideTypeLabel: selected.name,
          paymentMethodLabel: payment.name,
          notes: _notes,
          useWalletFirst: _selection.useWalletFirst,
          walletAmountMinor: walletSplit.walletMinor,
          agreedQuoteId: seenQuoteId ?? quote.id,
          priceAccepted: priceAccepted,
          cardHoldShown: holdShown,
        );
        if (rideId.trim().isEmpty) {
          throw StateError('Booking response did not contain a ride id.');
        }
        break;
      } catch (error) {
        if (priceAsk == 0 && isPriceChangedAsk(error) && mounted) {
          // PROMOTIONS price: the server's fresh amount is a full total;
          // the rider is asked what they pay for the quote booked.
          final fresh = switch (priceChangedAskFresh(error)) {
            final Money asked => priceAskPay(
              asked,
              totalMinor: quote.totalMinor,
              offMinor: quote.appliedOffMinor,
              currency: quote.currency,
            ),
            null => null,
          };
          if (await _acceptNewPrice(
            _quotePay(quote),
            fresh?.major ?? _quotePay(quote),
            selected,
          )) {
            if (!mounted) return;
            priceAccepted = true;
            continue;
          }
          await hold?.close();
          if (!mounted) return;
          // ignore: invalid_use_of_protected_member
          setState(() {});
          unawaited(_loadQuotes());
          return;
        }
        // PICKUP-CIRCLE-300 (contract.json#pickupLock.circle.booking): the
        // server did not take the shown quote at the moved pin (another
        // price area, or beyond its circle): price the pin and book again,
        // so a rise is asked before anything is booked.
        if (spot.keptQuote && isPickupCircleRefused(error) && mounted) {
          AppLog.info('booking.pickup_circle_refused');
          return _bookConfirmedPickup(
            selected,
            spot.withoutKeptQuote(),
            chosenPayment,
            hold,
            sameBooking: true,
          );
        }
        // D-4b: an agreement refusal (only if the server turns the rule
        // back on): the server's text. Nothing was booked or held.
        if (wallet != null && isWalletAgreementRefused(error)) {
          booking.clearCardCheck();
          await hold?.close();
          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text((error as ApiError).message)));
          return;
        }
        // Refused or unsure: back on Choose your ride, as before.
        // D-4a: a card refusal (declined, bank check, too many attempts).
        if (CardHold.paysByCard(payment.brand)) {
          final step = await cardRefusal.handle(
            error,
            booking.cardActionConfirmer,
            beforeCheck: () async => hold?.startSearching(),
          );
          // Every way out but the repeat forgets the bank check.
          if (step is! CardBookingRetry) booking.clearCardCheck();
          if (step != null && !mounted) {
            await hold?.close();
            return;
          }
          switch (step) {
            case CardBookingRetry(:final paymentIntentId):
              booking.useCardCheck(paymentIntentId);
              continue;
            case CardBookingDeclined():
              final choice =
                  await hold?.showDeclined(payment.name) ??
                  DeclinedChoice.close;
              await hold?.close();
              if (mounted && choice == DeclinedChoice.changeMethod) {
                await _showPaymentPicker();
              }
              return;
            case CardBookingCancelled():
              await hold?.close();
              return;
            case CardBookingBlocked():
              await hold?.close();
              if (!mounted) return;
              final cash = _selection.payments().any((p) => p.brand == 'cash');
              if (await CardAttemptsBlockedDialog.show(
                    context,
                    offerPayInCar: cash,
                  ) &&
                  mounted) {
                // ignore: invalid_use_of_protected_member
                setState(() => _selection.selectPaymentByBrand('cash'));
              }
              return;
            case null:
              break;
          }
        }
        await hold?.close();
        if (!mounted) return;
        if (error is ApiError && error.detail == 'active_trip_exists') {
          await _openRideAlreadyGoing();
          return;
        }
        // PROMOTIONS wire (0.18.213): the quote's discount can no longer
        // be given. Nothing was booked; the rider is told and Choose your
        // ride is priced again, so the next booking is at a price shown.
        if (isDiscountNotAvailable(error)) {
          _offerEnded();
          return;
        }
        // Fable research M1: the real card hold is above the one shown.
        // Nothing was booked or held; the rider is told (the contract's
        // words) and gets a fresh price, as for an ended offer.
        if (isCardHoldChanged(error)) {
          _cardHoldChanged();
          return;
        }
        // v0.18.10 (owner G8 item 2): a payment method the server does
        // not take is said plainly, then back to the payment choice;
        // never a silent return to Select Ride.
        // G16-1: a paused account cannot book; it is said plainly.
        if (error is ApiError && error.detail == 'account_suspended') {
          // v0.18.43 §64: the projection is Rider.moderation; a paused or
          // banned rider gets the level screen.
          final level = RiderModeration.fromRider(error.projection);
          if (level.blocksRiding) RiderModeration.current.value = level;
          SafetyNotice.show(
            ScaffoldMessenger.of(context),
            SnackBar(
              key: const ValueKey('booking-account-suspended'),
              content: Text(context.l10n.accountSuspended),
            ),
          );
          return;
        }
        if (error is ApiError &&
            PaymentRefusal.opensPaymentChoice(error.detail)) {
          await _paymentMethodRefused(error.detail);
          return;
        }
        // J10 (v0.18.84 debtModel.maxRiderDebt): pay in car is paused while
        // the rider owes at or above the max; said plainly, then the
        // payment choice (card, Apple Pay and wallet stay allowed).
        if (RiderDebtRefusal.messageOf(error) case final text?) {
          await _riderDebtAboveMax(text);
          return;
        }
        // RC-09: a booking that may exist on the server is not "refused".
        final uncertain = BookingController.mayHaveBooked(error);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uncertain
                  ? context.l10n.bookingUncertain
                  : context.l10n.bookingFailed,
            ),
          ),
        );
        unawaited(_loadQuotes());
        return;
      }
    }

    if (!mounted) {
      await RideRestoreCoordinator.instance.recoverCreatedFinding(
        rideId,
        realtime: widget.realtime,
      );
      return;
    }

    final existingOwner = FindingDriverController.active;
    if (existingOwner != null) {
      final authoritativeRideId = await (widget.booking ?? BookingController())
          .reconcileCreatedFinding(rideId);
      if (!mounted) {
        if (authoritativeRideId == rideId) {
          await RideRestoreCoordinator.instance.recoverCreatedFinding(
            rideId,
            realtime: widget.realtime,
          );
        }
        return;
      }

      final ownerAfterReconcile = FindingDriverController.active;
      if (authoritativeRideId != rideId ||
          ownerAfterReconcile?.ownedRideId == rideId) {
        return;
      }
    }

    // v0.18.169 (contract.json#riderTripRouteLine): the line the booking
    // saved with this ride, so Finding drivers keeps it.
    final routeLine = await savedTripRouteLine(rideId);
    // PROMOTIONS price (0.18.213): from here on the discount is the
    // created trip's own (its Movera-paid discount fare line).
    final discountMinor = await savedTripDiscountMinor(rideId);
    if (!mounted) {
      await RideRestoreCoordinator.instance.recoverCreatedFinding(
        rideId,
        realtime: widget.realtime,
      );
      return;
    }
    SheetCoordinator.instance.open(RideSheet.finding);
    try {
      final navigator = Navigator.of(context);
      final finding = RideStageTransition<void>(
        FindingDrivers(
          pickupAddress: _pickupAddress,
          destinationAddress: widget.destinationAddress,
          pickupPosition: _pickupPosition,
          destinationPosition: widget.destinationPosition,
          rideType: selected.name,
          price: authoritativePrice,
          moveraDiscountMinor: discountMinor,
          currency: quote.currency,
          paymentMethod: payment.name,
          paymentMethodId: payment.brand,
          walletAmountMinor: walletSplit.walletMinor,
          notes: _notes,
          stops: stops,
          realtime: widget.realtime,
          // route-eta-2026-12-01 (Fable review): the server's only.
          etaMinutes: quote.pickupMinutes,
          tripMinutes: quote.tripMinutes,
          routePolyline: routeLine,
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      );
      // Straight from Set pickup to Finding: nothing in between.
      await (hold == null
          ? navigator.push(finding)
          : hold.replaceWith(navigator, finding));
    } finally {
      SheetCoordinator.instance.close(RideSheet.finding);
    }
  }
}
