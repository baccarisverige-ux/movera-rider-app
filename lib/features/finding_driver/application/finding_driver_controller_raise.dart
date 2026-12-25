part of 'finding_driver_controller.dart';

/// Rule 25 split (owner 2026-11-05 "Split, then fix"): the price raise,
/// moved from finding_driver_controller.dart without a change.
extension _FindingDriverRaise on FindingDriverController {
  Future<bool> _raisePrice(Money increase) async {
    if (!increase.isPositive || increase.currency != currency) return false;
    final snapshot = _snapshot;
    final id = snapshot?.rideId ?? ride.rideId;
    if (snapshot == null || id == null) return false;
    final next = Money(
      snapshot.fare.amountMinor + increase.amountMinor,
      currency,
    ).major;
    // v0.18.6 (G4-E4): never above the zone's raise limit.
    if (snapshot.fare.amountMinor + increase.amountMinor >
        Money.fromLegacyMajor(maxOfferPrice, currency).amountMinor) {
      editFeedback = L10n.current.raiseAboveLimit;
      _onTick?.call(elapsedSeconds);
      return false;
    }
    if (await _walletCannotPay(snapshot, next)) {
      // rider-r5-16: as Select Ride refuses the wallet for a fare above
      // its balance (rider-74), a wallet trip is not raised above it.
      editFeedback = L10n.current.walletTooLowForRide;
      _onTick?.call(elapsedSeconds);
      return false;
    }
    final editToken = _beginEdit();
    if (editToken == null) {
      editFeedback = _assigned || _assignmentPending
          ? L10n.current.editOfferTooLate
          : L10n.current.editOfferFailed;
      _onTick?.call(elapsedSeconds);
      return false;
    }
    editFeedback = null;
    _onTick?.call(elapsedSeconds);
    // D-012: send only the rider's intent — how much to raise the offer by.
    // The client-computed total is a preview for the button label, never a
    // value the server is asked to accept. The fare shown afterwards is the
    // one the server's response actually carries.
    final intent = jsonEncode({
      'rideId': id,
      'fromPrice': snapshot.price,
      'offerIncrease': increase.toJson(),
    });
    try {
      // R-O2: raised on the trip this search last saw.
      // The request as last sent: the repeat after the bank's check is the
      // same one (same body, same key).
      var version = _priceMutation.versionFor(
        intent,
        ride.projectionVersionOf(id),
      );
      var key = _priceMutation.keyFor(intent);
      bool stillSearching() =>
          !_appliedEditDropped(editToken) && !_assigned && !_assignmentPending;
      // An Apple Pay / Google Pay ride: the rider approves the new total in
      // the sheet when more must be held. The approved raise is another
      // body, so it has its own key.
      late final WalletApprovedSend wallet;
      void approvedUnder(String next) {
        key = next;
        if (wallet.approved case final pm?) {
          _raiseApproval = (key: next, approved: pm);
        }
      }

      wallet = WalletApprovedSend(
        brand: snapshot.paymentMethodId ?? snapshot.paymentMethod,
        total: TripDiscount.less(
          Money(snapshot.fare.amountMinor + increase.amountMinor, currency),
          snapshot.moveraDiscountMinor,
        ),
        pickupLat: snapshot.pickupLat,
        pickupLng: snapshot.pickupLng,
        approval: _walletApproval,
        approved: _raiseApproval?.key == key ? _raiseApproval?.approved : null,
        isOpen: stillSearching,
        onApproved: () {
          _priceMutation.reset();
          final next = _priceMutation.keyFor(intent);
          version = _priceMutation.versionFor(
            intent,
            ride.projectionVersionOf(id) ?? version,
          );
          approvedUnder(next);
        },
      );
      // Contract v0.5.5 (owner decision 25): on the live wire the raise is
      // its own command, with the trip version the rider last saw; the
      // server answers the TripProjection with the new fare. The demo's
      // mock keeps the pre-v0.5 PATCH.
      Future<Map<String, dynamic>> raise() => api.contractWire
          ? api.post(
              '/api/v1/trips/${Uri.encodeComponent(id)}/raise-price',
              body: {
                'increase': increase.toJson(),
                'expectedVersion': ?version,
                // contract.json#cardPayments.walletRiderApproval.
                'walletPaymentMethodId': ?wallet.approved,
              },
              idempotencyKey: key,
            )
          : api.patch(
              '/api/v1/rides/$id',
              // Contract v0.3.0: the raise as Money, not kronor.
              body: {
                'offerIncrease': increase.toJson(),
                'expectedVersion': ?version,
              },
              idempotencyKey: key,
            );
      Future<Map<String, dynamic>> send() async {
        try {
          return await raise();
        } on ApiError catch (error) {
          // v0.18.32 L33 (contract.json#bookedRideSeen.versionRetry): the trip
          // moved on (a booked ride being searched, a new offer): the 409
          // carries it; the raise is sent once more with its version (a new
          // key: nothing was applied). A second refusal reaches the rider.
          final fresh = error.code == 'version_mismatch'
              ? (error.projection?['version'])
              : null;
          // A driver took the ride, or the card is stopped for now: nothing
          // is sent again.
          if (_driverTook(error) || error.detail == 'card_attempts_blocked') {
            rethrow;
          }
          if (fresh is! num) {
            // Not stale: as before (rider-u97), a retryable error is sent
            // again with the same key; anything else reaches the rider.
            if (!error.isRetryable) rethrow;
          } else {
            _priceMutation.reset();
            approvedUnder(_priceMutation.keyFor(intent));
            version = _priceMutation.versionFor(intent, fresh.toInt());
          }
        } catch (_) {
          // rider-u97: a timeout or dropped connection says nothing about
          // whether the server applied the raise. The same request again
          // (same key) gets the server's answer and the fare it applied.
        }
        if (_appliedEditDropped(editToken)) throw const _RaiseDropped();
        return raise();
      }

      // The extra hold of a raise on a card ride: the bank's check opens
      // once, then the same raise goes again; the server finds its own hold
      // by the ride and the new price.
      final sent = await CardCheckedSend(
        _confirmer ?? StripeCardActionConfirmer(api: api),
        isOpen: stillSearching,
      ).send(() => wallet.send(send));
      final Map<String, dynamic> response;
      switch (sent) {
        case CardSendDone(:final value):
          response = value;
        case CardSendClosed():
          // A driver came during the check, else the rider closed it: the
          // old offer stands and nothing is said (an empty text).
          return _raiseClosed();
        case CardSendCouldNotStart():
          _priceMutation.reset();
          return _raiseStopped(L10n.current.paymentSwitchBankCheck);
        case CardSendRefused():
          _priceMutation.reset();
          return _raiseStopped(L10n.current.paymentSwitchDeclined);
        case CardSendBlocked():
          _priceMutation.reset();
          return _raiseStopped(L10n.current.cardAttemptsBlocked);
      }
      _priceMutation.succeeded(intent);
      ride.observeProjection(response);
      if (_appliedEditDropped(editToken)) return false;
      _bumpDismissed = true;
      _bumpOpened = false;
      final serverPrice = _serverPrice(response);
      if (serverPrice == null) {
        // Accepted, but the response did not say what the fare now is.
        // Keep showing the last fare the server confirmed rather than
        // assuming the preview total is what happened.
        offerConfirmation = null;
        editFeedback = L10n.current.offerSentUnconfirmed;
        AppLog.warning(
          'ride.offer.price_unconfirmed',
          extra: {'rideId': id, 'increase': increase.majorString},
        );
        _onTick?.call(elapsedSeconds);
        _reportQa();
        return true;
      }
      _priceUpdated = true;
      // PROMOTIONS price (0.18.213): the rider reads what they pay, the
      // new fare less the trip's Movera discount: the answer's own
      // discount line, else the trip read again at once; none when the
      // fresh trip has no discount line (never an old one).
      final answered = response['ride'];
      final discountMinor = await TripDiscountRefresh.after(
        lastMinor: snapshot.moveraDiscountMinor,
        tripId: id,
        currency: currency,
        fareMajor: serverPrice,
        answer: answered is Map ? answered : response,
        api: api,
      );
      if (_appliedEditDropped(editToken)) return false;
      offerConfirmation = L10n.current.offerUpdatedTo(
        formatMoney(
          Money.fromLegacyMajor(
            TripDiscount.payMajor(serverPrice, discountMinor, currency),
            currency,
          ),
        ),
      );
      editFeedback = offerConfirmation;
      _snapshot = snapshot.copyWith(
        status: ride.status,
        price: serverPrice,
        moveraDiscountMinor: discountMinor,
        savedAt: DateTime.now(),
        maxOfferMinor: FindingDriverController._serverMaxOfferMinor(response),
        bookedFareMinor: _serverBookedFareMinor(response),
      );
      await _store.save(_snapshot!);
      if (_appliedEditDropped(editToken)) return false;
      AppLog.info(
        'ride.offer.updated',
        extra: {
          'rideId': id,
          'increase': increase.majorString,
          'serverPrice': serverPrice,
          if (serverPrice != next) 'previewPrice': next,
        },
      );
      _onTick?.call(elapsedSeconds);
      _reportQa();
      return true;
    } on _RaiseDropped {
      return false;
    } on WalletApprovalClosed {
      return _appliedEditDropped(editToken) && !_assigned && !_assignmentPending
          ? false
          : _raiseClosed();
    } catch (error) {
      if (_driverTook(error)) {
        _priceMutation.reset();
        return _raiseStopped(L10n.current.editOfferTooLate);
      }
      if (error is ApiError && error.detail == 'wallet_no_higher_price') {
        _priceMutation.reset();
        return _raiseStopped(
          L10n.current.walletNoHigherPrice(
            walletNameOf(snapshot.paymentMethodId ?? snapshot.paymentMethod),
          ),
        );
      }
      if (error is ApiError && error.detail == 'payments_unavailable') {
        // 503: Stripe cannot be asked, no raise (contract
        // cardPayments.errorTexts).
        _priceMutation.reset();
        return _raiseStopped(L10n.current.cardPaymentsDown);
      }
      if (FindingDriverController._raiseTooHigh(error)) {
        // v0.18.6 (G4-E4): the server's limit is lower than this screen
        // knew (the admin lowered it). Nothing changed; the zone's config
        // is read again so the buttons over the limit go away.
        _priceMutation.reset();
        editFeedback = L10n.current.raiseAboveLimit;
        onRaiseLimitRefused?.call();
        _onTick?.call(elapsedSeconds);
        _reportQa();
        return false;
      }
      editFeedback = _staleEdit(error, _priceMutation)
          ? rideJustChangedMessage
          : L10n.current.editOfferFailed;
      _onTick?.call(elapsedSeconds);
      _reportQa();
      return false;
    } finally {
      _finishEdit(editToken);
    }
  }

  /// The bank's check or the wallet's sheet was closed, by the rider or
  /// because a driver came.
  bool _raiseClosed() {
    _priceMutation.reset();
    return _raiseStopped(
      _assigned || _assignmentPending ? L10n.current.editOfferTooLate : '',
    );
  }

  /// Nothing was raised; the rider reads [text] (empty: nothing).
  bool _raiseStopped(String text) {
    editFeedback = text;
    _onTick?.call(elapsedSeconds);
    _reportQa();
    return false;
  }

  /// The server refused because the ride has a driver now.
  static bool _driverTook(Object error) =>
      error is ApiError &&
      const {
        'accepted',
        'driver_to_pickup',
        'arrived',
      }.contains(error.projection?['status']);
}

/// The search ended while a raise was on its way: nothing more is sent.
class _RaiseDropped implements Exception {
  const _RaiseDropped();
}
