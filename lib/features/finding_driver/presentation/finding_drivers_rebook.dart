part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

// "Search again" of [FindingDrivers] after the search ended with no driver
// (Rule 25 split from finding_drivers.dart; PROMOTIONS price 0.18.213 adds
// the like-with-like price check and the 409 `discount_not_available` path).
extension _FindingDriversRebook on _FindingDriversState {
  /// The sheet of a search that found no driver, until a new ride is
  /// requested (true) or the rider leaves it.
  Future<bool> _offerAgain(RideSnapshot ended) async {
    // RIDE-19: the server found no driver. Offer the same request again, or
    // a different route from "Where to?".
    final debt = SearchAgainDebt(
      method: _payment,
      bookedBrand: ended.paymentMethodId,
      currency: ended.currency,
    );
    var choice = await showNoDriverFoundSheet(context, debt: debt);
    while (mounted && choice == NoDriverChoice.tryAgain) {
      final outcome = await _requestAgain(ended, debt);
      if (outcome == _Rebook.started) return true;
      if (!mounted) break;
      if (outcome == _Rebook.declined) {
        // rider-u107: "Not now" on the new price, or no payment; the rider
        // decides again.
        choice = await showNoDriverFoundSheet(context, debt: debt);
        continue;
      }
      if (outcome != _Rebook.uncertain) break;
      // rider-u108: the new ride may exist on the server. The rider stays
      // here and may send the same booking again (same key, so never a
      // second ride) rather than being sent Home with a live ride unseen.
      choice = await showNoDriverFoundSheet(
        context,
        message: context.l10n.bookingUncertain,
        debt: debt,
      );
    }
    return false;
  }

  /// Requests the same route, category and payment again as a new booking
  /// (a new ride, so a new idempotency key; a retry after an uncertain
  /// answer reuses it).
  ///
  /// PROMOTIONS price (0.18.213): prices are compared like with like, what
  /// the rider pays (the ended trip's fare less its discount against the
  /// fresh quote's total less its applied discount), so a discount that is
  /// gone is a rise the rider is asked about and one that appeared is not.
  /// [seen] is the price the rider last saw when the server refused a
  /// booking's discount (409 `discount_not_available`): the route is then
  /// priced once more and that price asked. What the ride takes of [debt]
  /// unseen: nothing is ordered, the sheet says it first.
  Future<_Rebook> _requestAgain(
    RideSnapshot ended,
    SearchAgainDebt debt, {
    Money? seen,
  }) async {
    String rideId;
    final booking = widget.booking ?? BookingController();
    // rider-u107: price the route again first. A price other than the one
    // the rider last saw (a surge, or their raise from the last search) is
    // booked only once they accept it, as on Select Ride.
    var quote = _rebookQuote;
    final resend = quote != null;
    if (quote == null) {
      setState(() => _rebooking = true);
      try {
        quote = await booking.freshQuote(
          rideType: ended.categoryId!,
          pickupAddress: ended.pickupAddress,
          destinationAddress: ended.destinationAddress,
          pickupLat: ended.pickupLat,
          pickupLng: ended.pickupLng,
          destinationLat: ended.destinationLat,
          destinationLng: ended.destinationLng,
          stops: ended.stops,
          paymentMethod: _payment.rebookBrand(ended.paymentMethodId),
        );
      } catch (_) {
        _showCancelNotice(L10n.current.rebookFailed);
        return _Rebook.failed;
      } finally {
        if (mounted) setState(() => _rebooking = false);
      }
      if (!mounted) return _Rebook.failed;
      if (!debt.seen(quote)) return _Rebook.declined;
      final shown = seen ?? ended.payFare;
      final next = Money(quote.payMinor, quote.currency);
      // v0.18.174: only a rise is asked; a drop searches at the lower price.
      final rise = priceChangeNeedsAsk(shown, next);
      if (rise &&
          seen == null &&
          offerLostByMethod(
            hadDiscount: ended.moveraDiscountMinor > 0,
            quote: quote,
            brand: _payment.rebookBrand(ended.paymentMethodId),
          )) {
        _showCancelNotice(L10n.current.promotionOfferMethod);
      }
      if (rise && !await _acceptNewPrice(shown, next, ended.categoryId)) {
        return _Rebook.declined;
      }
      if (!mounted) return _Rebook.failed;
      _rebookQuote = quote;
      _rebookPrice = next;
      _rebookPriceAccepted = rise;
    }
    final priced = quote;
    setState(() => _rebooking = true);
    // v0.18.174 (contract.json#priceChangeAsk): the booking names the quote
    // the rider saw; a 409 price_changed_ask shows the server's price in the
    // v8 popup and a yes sends it again with priceAccepted (asked once).
    // v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
    // rider SAW: the popup's after a yes, else the one the ended ride was
    // booked on. It stays the same on a resend after a 409.
    final seenQuoteId = _rebookPriceAccepted
        ? priced.id
        : (ended.quoteId ?? AppScope.instance.ride.bookedQuoteId);
    // The same payment steps as Book now: the Apple Pay / Google Pay sheet
    // with the new price, the bank's check, a refused card.
    final brand = _payment.rebookBrand(ended.paymentMethodId)!;
    final pickup = LatLng(ended.pickupLat, ended.pickupLng);
    final payments = searchAgainPayment(
      booking,
      brand: brand,
      pickup: pickup,
      isMounted: () => mounted,
      resend: resend,
    );
    for (var priceAsk = 0; ; priceAsk++) {
      try {
        final result = await payments.book(
          amount: _rebookPrice!,
          sheetLabel: L10n.current.walletSheetLabel,
          post: () => booking.submitFinding(
            pickupAddress: ended.pickupAddress,
            destinationAddress: ended.destinationAddress,
            pickupLat: ended.pickupLat,
            pickupLng: ended.pickupLng,
            destinationLat: ended.destinationLat,
            destinationLng: ended.destinationLng,
            rideType: ended.categoryId!,
            price: Money(priced.totalMinor, priced.currency).major,
            quoteId: priced.id,
            quoteSignedPayload: priced.signedPayload,
            quoteExpiresAt: priced.expiresAt,
            quoteTotalMinor: priced.totalMinor,
            quoteCurrency: priced.currency,
            paymentMethod: brand,
            rideTypeLabel: widget.rideType,
            paymentMethodLabel: _payment.label,
            notes: widget.notes,
            stops: ended.stops,
            // J10 (v0.18.84 debtModel.walletSwitch): on while the rider owes.
            useWalletFirst:
                widget.walletAmountMinor > 0 ||
                RiderOutstanding.current.value.inCurrency(priced.currency) !=
                    null,
            walletAmountMinor: widget.walletAmountMinor,
            agreedQuoteId: seenQuoteId,
            priceAccepted: _rebookPriceAccepted,
          ),
        );
        if (result is BookingPaid) {
          rideId = result.rideId;
          break;
        }
        // Nothing was booked: the rider stays on the ended ride and decides
        // again; the route is then priced anew.
        _rebookQuote = null;
        _rebookPriceAccepted = false;
        if (!mounted) return _Rebook.failed;
        setState(() => _rebooking = false);
        await showSearchAgainPaymentStop(
          context,
          result,
          method: _payment,
          pickup: pickup,
          cardDebt: priced.cardDebt,
        );
        return _Rebook.declined;
      } catch (error) {
        // PROMOTIONS price (0.18.213): the quote's discount can no longer
        // be given. Nothing was booked: the rider is told, the route is
        // priced again and the new price asked (once).
        if (isDiscountNotAvailable(error) && seen == null && mounted) {
          _rebookQuote = null;
          _rebookPriceAccepted = false;
          setState(() => _rebooking = false);
          _showCancelNotice(L10n.current.promotionOfferEnded);
          return await _requestAgain(
            ended,
            debt,
            seen: Money(priced.payMinor, priced.currency),
          );
        }
        if (priceAsk == 0 &&
            !payments.bankChecked &&
            isPriceChangedAsk(error) &&
            mounted) {
          setState(() => _rebooking = false);
          final shown = Money(priced.payMinor, priced.currency);
          // PROMOTIONS price: the server's fresh amount is a full total;
          // the rider is asked what they pay for this quote.
          final fresh = switch (priceChangedAskFresh(error)) {
            final Money asked => priceAskPay(
              asked,
              totalMinor: priced.totalMinor,
              offMinor: priced.appliedOffMinor,
              currency: priced.currency,
            ),
            null => shown,
          };
          final yes = await _acceptNewPrice(shown, fresh, ended.categoryId);
          if (!mounted) return _Rebook.failed;
          if (!yes) {
            _rebookQuote = null;
            _rebookPriceAccepted = false;
            return _Rebook.declined;
          }
          _rebookPriceAccepted = true;
          // Apple Pay / Google Pay asks again with this price.
          _rebookPrice = fresh;
          setState(() => _rebooking = true);
          continue;
        }
        booking.clearCardCheck();
        // RC-09: a timeout or dropped connection may still have booked it.
        if (BookingController.mayHaveBooked(error)) return _Rebook.uncertain;
        _rebookQuote = null;
        // J10 (v0.18.84): 409 rider_debt_above_max says what is owed.
        _showCancelNotice(
          RiderDebtRefusal.messageOf(error) ?? L10n.current.rebookFailed,
        );
        return _Rebook.failed;
      } finally {
        if (mounted) setState(() => _rebooking = false);
      }
    }
    _rebookQuote = null;
    _rebookPriceAccepted = false;
    if (rideId.trim().isEmpty) return _Rebook.failed;
    if (!mounted) {
      // The new ride exists on the server: it gets a screen now.
      await RideRestoreCoordinator.instance.recoverCreatedFinding(
        rideId,
        realtime: widget.realtime,
      );
      return _Rebook.started;
    }
    final booked = await _match.storedRide(rideId: rideId);
    if (!mounted) return _Rebook.failed;
    if (booked != null) _adoptRoute(booked);
    _leaving = false;
    _terminalPending = null;
    _matchedPending = false;
    _driverMatched.value = false;
    _nearbyPaintKey = 0;
    setState(() {});
    _startMatching(
      price: booked?.price ?? ended.price,
      // The new trip's own discount (none when it has no discount line).
      discountMinor: booked?.moveraDiscountMinor ?? 0,
      searchStartedAt: booked?.searchStart,
      createdAt: booked?.createdAt,
    );
    _loadMapBits();
    return _Rebook.started;
  }

  /// rider-u107: the same "Price updated" question Select Ride asks.
  Future<bool> _acceptNewPrice(Money shown, Money next, String? categoryId) =>
      showRebookPriceDialog(
        context,
        shown: shown,
        next: next,
        categoryName: rebookCategoryName(widget.rideType, categoryId),
      );
}
