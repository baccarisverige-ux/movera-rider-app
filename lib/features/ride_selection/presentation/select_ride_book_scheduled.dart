part of 'select_ride.dart';

extension _SelectRideBookScheduled on _SelectRideState {
  Future<void> _bookScheduled() async {
    // Set pickup of a card booking: it stays, its button spinning, until the
    // card is held (as a ride now). Every message shows after it closed.
    SetPickupHold? hold;
    final booking = widget.booking ?? BookingController();
    try {
      final pickupConfirmedBefore = _pickupConfirmed;
      if (_selection.scheduledFor == null) {
        await _chooseLater();
      } else if (_returnTimeNeedsPicker) {
        // Route the rider through the shared validated picker, which opens on
        // the prefill clamped to the next legal slot.
        await _chooseLater(initial: _selection.scheduledFor);
      }
      if (_selection.scheduledFor == null || !mounted) return;
      // Still stale after the picker: the rider dismissed it, so book nothing.
      // Unless the pickup spot was confirmed in that same pass - then the
      // chosen time went stale on the pickup screen, and the re-pick below
      // must ask again rather than silently dropping the booking.
      if (_returnTimeNeedsPicker && _pickupConfirmed == pickupConfirmedBefore) {
        return;
      }
      await _withParkedMap(() async {
        if (!mounted) return;
        // rider-r4-34: as Book now, the generic Card row needs a saved card
        // first; a reservation is never paid by "Card" with none behind it.
        final method = _selection.selectedPaymentItem();
        if (method?.brand == 'cards' && !_selection.hasSavedCard) {
          if (await _addCardFirst() == null || !mounted) return;
        }
        SetPickupResult? spot;
        if (!_pickupConfirmed) {
          // Same Set pickup sheet as Book now, ending in "Confirm and
          // schedule" instead of a search.
          final ride = _selectedRideOrNull;
          if (ride == null) return;
          // rider-r4-30: the date picker can outlast the quote; Set pickup
          // shows a live quote, never the list price it falls back to.
          if (_bookableQuote(ride.id) == null) {
            final fresh = await _quoteAfterPickup(ride);
            if (!mounted) return;
            if (fresh == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.l10n.priceUnavailableRefreshing),
                ),
              );
              unawaited(_loadQuotes());
              return;
            }
          }
          _pinQuote = null;
          _pinQuoteAdopted = false;
          spot = await _openSetPickup(
            ride,
            confirmLabel: context.l10n.confirmAndSchedule,
            scheduledPickup: _selection.scheduledFor,
            holdOnConfirm: true,
          );
          hold = spot?.hold;
          final chosen = _selection.selectedPaymentItem()?.brand ?? 'cash';
          if (!CardHold.paysByCard(chosen)) await hold?.close();
          if (!mounted) return;
          if (spot == null) {
            // rider-u188: as Book now, the pin's price belongs to a point
            // the rider did not confirm.
            if (_pinQuoteAdopted) unawaited(_loadQuotes());
            return;
          }
          _pickupAddress = spot.address;
          _pickupPosition = spot.position;
          _platformPayAfterPinMove();
          _roadRoutePoints = null;
          unawaited(_refreshRoadRoute());
          _pickupConfirmed = true;
          _notes = _notes.withBagLevel(spot.bagLevel);
          // rider-r3-6: Card may have been picked on Set pickup.
          if (_selection.selectedPaymentItem()?.brand == 'cards' &&
              !_selection.hasSavedCard) {
            if (await _addCardFirst() == null || !mounted) return;
          }
        }
        if (_returnTimeNeedsPicker) {
          await hold?.close();
          if (!mounted) return;
          // The prefill went stale while the rider confirmed the pickup spot.
          final when = await ScheduleDateTimeSelector.choose(
            context,
            initial: _selection.scheduledFor,
            // rider-89: Arrive by needs the trip estimate here too.
            tripMinutes: _tripMinutes(),
            timeZone: _pickupSchedule.timeZone,
            horizonDays: _pickupSchedule.horizonDays,
            freeChangeBeforeMin:
                _zoneConfig?.freeChangeBeforeMin ??
                RiderAppConfig.defaultFreeChangeBeforeMin,
          );
          if (when == null || !mounted) return;
          _selection.scheduleFor(when);
        }
        final booked = _selectedRideOrNull;
        if (booked == null) return;
        // rider-79: as Book now, the price booked is the confirmed
        // pickup's: a pin price still loading is waited for, and a quote
        // from another point is priced again.
        final bookable = await _quoteAfterPickup(booked);
        if (!mounted) return;
        final payment = _selection.selectedPaymentItem();
        if (bookable == null || payment == null) {
          await hold?.close();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                payment == null
                    ? context.l10n.noPaymentMethod
                    : context.l10n.priceUnavailableRefreshing,
              ),
            ),
          );
          unawaited(_loadQuotes());
          return;
        }
        // Fable research M1: the card hold the rider saw (then in the popup
        // they said yes to); the server never holds more.
        var holdShown = spot?.cardHoldShown;
        final shown = spot?.fareTotalKr;
        // v0.18.174: only a rise is asked; a drop books the lower price.
        var priceAccepted =
            shown != null &&
            // PROMOTIONS price: like with like, what the rider pays.
            priceChangeNeedsAsk(
              _selection.moneyOf(shown),
              Money(bookable.quote.payMinor, bookable.quote.currency),
            );
        if (priceAccepted) {
          // L-LATER-POPUP-HOLD: less the part Movera credit pays.
          holdShown = _selection.holdToAsk(payment.brand, bookable.quote);
        }
        if (priceAccepted &&
            !await _acceptNewPrice(
              shown,
              _quotePay(bookable.quote),
              booked,
              hold: holdShown,
            )) {
          if (!mounted) return;
          // ignore: invalid_use_of_protected_member
          setState(() {});
          unawaited(_loadQuotes());
          return;
        }
        if (!mounted) return;
        if (_walletCannotPay(bookable.price)) return;
        // rider-r4-28: the stops the price was quoted for are booked too.
        final stops = await _routeStops();
        if (!mounted) return;
        Reservation? created;
        Future<void> failed(Object error, StackTrace stack) async {
          final action = widget.editingReservationId == null
              ? ReservationAction.book
              : ReservationAction.edit;
          AppScope.instance.crashes.record(
            error,
            stack,
            operation: 'reservation.${action.name}',
          );
          // As Book now: a blocked rider gets the level screen.
          if (error is ApiError && error.detail == 'account_suspended') {
            final level = RiderModeration.fromRider(error.projection);
            if (level.blocksRiding) RiderModeration.current.value = level;
          }
          // As Book now (v0.18.5 legal.accept): the new terms open at once.
          if (error is ApiError && error.detail == 'terms_not_accepted') {
            final legal = widget.legal ?? AppScope.instance.legal;
            unawaited(legal.onTermsNotAccepted());
          }
          await hold?.close();
          if (mounted) {
            MoveraToast.show(
              context,
              reservationErrorMessage(error, action, paidWith: payment.brand),
            );
          }
        }

        // PROMOTIONS price: the price agreed is what the rider pays.
        var agreed = _quotePay(bookable.quote);
        var repriced = false;
        // R2 (owner 2026-11-20): the server's price for the booked ride is
        // not the one held here (or it ran out). Before, nothing was
        // booked, the old price stayed and every retry failed the same
        // way. Now the ride is priced again once from the confirmed
        // pickup, the rider agrees to a higher price first, and it is
        // booked. False: stop (said to the rider, or they said no).
        Future<bool> reprice(Object error, StackTrace stack) async {
          if (!mounted) return false;
          final fresh = repriced ? null : await _repriceAtPickup(booked);
          repriced = true;
          if (!mounted) return false;
          if (fresh == null) {
            await failed(error, stack);
            // The price that could not be booked does not stay.
            unawaited(_loadQuotes());
            return false;
          }
          // v0.18.174: only a rise is asked; a drop books the lower price.
          final asks = priceChangeNeedsAsk(
            _selection.moneyOf(agreed),
            _selection.moneyOf(_quotePay(fresh.quote)),
          );
          final newHold = _selection.holdToAsk(payment.brand, fresh.quote);
          if (asks &&
              !await _acceptNewPrice(
                agreed,
                _quotePay(fresh.quote),
                booked,
                hold: newHold,
              )) {
            if (!mounted) return false;
            // ignore: invalid_use_of_protected_member
            setState(() {});
            unawaited(_loadQuotes());
            return false;
          }
          if (!mounted) return false;
          if (_walletCannotPay(fresh.price)) return false;
          if (_quotePay(fresh.quote) > agreed) priceAccepted = true;
          agreed = _quotePay(fresh.quote);
          if (asks) holdShown = newHold;
          return true;
        }

        // The card, as a ride now: one bank check per booking, one wallet
        // sheet per price.
        final cardRefusal = CardBookingRefusal();
        final wallet = walletWireOf(payment.brand);
        String? cardCheck;
        ({String id, Money amount})? sheet;
        final editing = widget.editingReservationId != null;

        /// The declined sheet over Set pickup; "Change payment method" opens
        /// the payment choice. Without Set pickup only the choice.
        Future<void> declined() async {
          final choice = hold?.isOpen == true
              ? await hold!.showDeclined(payment.name)
              : DeclinedChoice.changeMethod;
          await hold?.close();
          if (mounted && choice == DeclinedChoice.changeMethod) {
            await _showPaymentPicker();
          }
        }

        // L-LATER-DOUBLE: "Book one more car" said yes once (never a third).
        var anotherCar = false;
        while (true) {
          if (!mounted) return;
          try {
            final amount = _selection.moneyOf(agreed);
            if (wallet != null && !editing && sheet?.amount != amount) {
              final answer = await booking.walletSheet(
                amount: amount,
                label: context.l10n.walletSheetLabel,
              );
              if (!mounted) return;
              final pm = answer.paymentMethodId;
              if (pm == null) {
                if (!answer.cancelled) await declined();
                return;
              }
              sheet = (id: pm, amount: amount);
            }
            created = await ScheduledRideCheckout.run(
              context,
              reservations: _reservations,
              selection: _selection,
              pickup: ReservationPlace(
                label: _quotePickupLabel,
                lat: _pickupPosition.latitude,
                lng: _pickupPosition.longitude,
              ),
              destination: ReservationPlace(
                label: widget.destinationAddress,
                lat: widget.destinationPosition.latitude,
                lng: widget.destinationPosition.longitude,
              ),
              pickupPosition: _pickupPosition,
              note: _driverNote(widget.note),
              parentReservationId: widget.parentReservationId,
              editingReservationId: widget.editingReservationId,
              original: widget.editingReservationId == null
                  ? null
                  : _reservations.byId(widget.editingReservationId!),
              // rider-63: the zone the time was picked in.
              timeZone: _pickupSchedule.timeZone,
              stops: [
                for (final stop in stops)
                  ReservationPlace(
                    label: stop.address,
                    lat: stop.latitude,
                    lng: stop.longitude,
                  ),
              ],
              // rider-r4-35: the quote ran out on Review changes.
              requote: (reviewed) => _requoteReviewed(booked, reviewed),
              priceAccepted: priceAccepted,
              cardCheck: cardCheck,
              walletMethodId: sheet?.id,
              cardHoldShown: holdShown,
              anotherCar: anotherCar,
              onBooked: () async => hold?.close(),
            );
            break;
          } on ApiError catch (error, stack) {
            // A bank check is used once.
            cardCheck = null;
            if (!editing && CardHold.paysByCard(payment.brand)) {
              final step = await cardRefusal.handle(
                error,
                booking.cardActionConfirmer,
              );
              if (!mounted) return;
              switch (step) {
                case CardBookingRetry(:final paymentIntentId):
                  cardCheck = paymentIntentId;
                  continue;
                case CardBookingDeclined():
                  await declined();
                  return;
                case CardBookingCancelled():
                  return;
                case CardBookingBlocked():
                  await hold?.close();
                  if (!mounted) return;
                  final cash = _selection.payments().any(
                    (p) => p.brand == 'cash',
                  );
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
              if (isCardHoldChanged(error)) {
                await hold?.close();
                if (mounted) _cardHoldChanged();
                return;
              }
            }
            if (!editing && PaymentRefusal.opensPaymentChoice(error.detail)) {
              await hold?.close();
              if (mounted) await _paymentMethodRefused(error.detail);
              return;
            }
            if (isAirportTerminalGone(error)) {
              await hold?.close();
              if (mounted) await _airportPointGone();
              return;
            }
            // Stale quote (2026-11-28): the quote ran out on the server
            // (409 conflict, reason quote_expired: movera-server
            // src/trips/service.ts:85). It is priced once
            // more from the confirmed pickup, as R2 below: a rise asks
            // the v8 popup, a drop or the same price books.
            if (error.reason == 'quote_expired') {
              if (!await reprice(error, stack)) return;
              continue;
            }
            // PROMOTIONS wire (0.18.213): the quote's discount can no
            // longer be given; nothing was booked, new prices are shown.
            if (isDiscountNotAvailable(error)) {
              await hold?.close();
              if (mounted) _offerEnded();
              return;
            }
            // v0.18.174 (contract.json#priceChangeAsk): the server booked a
            // higher price than the one agreed: the v8 popup shows the
            // server's price; a yes sends it again with priceAccepted.
            if (!isPriceChangedAsk(error) || priceAccepted || !mounted) {
              await failed(error, stack);
              return;
            }
            // PROMOTIONS price: the server's fresh amount is a full total;
            // the rider is asked what they pay for the quote held here.
            final held = _selection.authoritativeQuotes[booked.id];
            final fresh = switch (priceChangedAskFresh(error)) {
              final Money asked when held != null => priceAskPay(
                asked,
                totalMinor: held.totalMinor,
                offMinor: held.appliedOffMinor,
                currency: held.currency,
              ),
              final asked => asked,
            };
            final next = fresh?.major ?? agreed;
            if (!await _acceptNewPrice(agreed, next, booked)) {
              if (!mounted) return;
              // ignore: invalid_use_of_protected_member
              setState(() {});
              unawaited(_loadQuotes());
              return;
            }
            if (!mounted) return;
            priceAccepted = true;
          } on ScheduledQuoteRequiredException catch (error, stack) {
            if (!await reprice(error, stack)) return;
          } on SameRideBookedException catch (same) {
            // L-LATER-DOUBLE (contract 0.18.247 bookLater.sameBooked): the
            // same later ride was booked minutes ago; nothing new was booked.
            await hold?.close();
            if (!mounted) return;
            final choice = await SameRideBookedDialog.show(context, same);
            if (!mounted) return;
            switch (choice) {
              case SameRideBookedChoice.viewBooked:
                // The booking ends here: the next one starts as Me.
                GuestRiderDraft.instance.clear();
                await UpcomingReservationPage.openFromHome(
                  context,
                  reservationId: same.ride.reservationId,
                  controller: _reservations,
                );
                return;
              case SameRideBookedChoice.oneMore when !anotherCar:
                // One more car: a new price and a new key (the repository
                // quotes and keys each booking of its own).
                anotherCar = true;
                continue;
              case SameRideBookedChoice.oneMore:
              case null:
                return;
            }
          } on EarlierRideBookedException catch (earlier) {
            // The last try had no answer but was booked: the rider sees that
            // ride (it can be changed there), not a second one.
            await hold?.close();
            if (!mounted) return;
            MoveraToast.show(context, context.l10n.resEarlierBooked);
            await UpcomingReservationPage.openFromHome(
              context,
              reservationId: earlier.ride.reservationId,
              controller: _reservations,
            );
            return;
          } catch (error, stack) {
            await failed(error, stack);
            return;
          }
        }
        if (!mounted || created == null) return;
        final opener = widget.onScheduled;
        if (opener != null) {
          await opener(context, created.reservationId);
          return;
        }
        Navigator.pop(context, created);
      });
    } finally {
      await hold?.close();
      _releaseBookingLock();
    }
  }
}
