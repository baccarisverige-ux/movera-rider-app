part of 'finding_driver_controller.dart';

extension _FindingDriverEdits on FindingDriverController {
  int? _beginEdit() {
    if (_assigned ||
        _assignmentPending ||
        _editInFlight ||
        _cancelInFlight ||
        _cancelled ||
        _terminated ||
        _disposed) {
      return null;
    }
    _editInFlight = true;
    _editEpoch += 1;
    return _editEpoch;
  }

  bool _editInvalid(int token) =>
      token != _editEpoch || _cancelled || _terminated || _disposed;

  /// An edit the server applied is dropped only when the search it belongs
  /// to is over: a cancel started meanwhile that has not committed does
  /// not undo it (rider-u96).
  bool _appliedEditDropped(int token) =>
      _editInvalid(token) &&
      (token != _editRacedByCancel || _cancelled || _terminated || _disposed);

  void _finishEdit(int token) {
    if (token == _editEpoch || _editInFlight) {
      _editInFlight = false;
    }
    _onTick?.call(elapsedSeconds);
    if (_assignmentPending &&
        !_cancelInFlight &&
        !_cancelled &&
        !_terminated &&
        !_disposed) {
      _assignmentPending = false;
      _completeAssigned();
    }
  }

  /// Whether [snapshot] is paid with the wallet and its balance (in the
  /// trip's currency) is below [total]. False when unknown.
  Future<bool> _walletCannotPay(RideSnapshot snapshot, double total) async {
    final methodId = snapshot.paymentMethodId;
    final byWallet = methodId != null
        ? methodId == 'wallet'
        : WalletController.isWalletPayment(snapshot.paymentMethod);
    if (!byWallet) return false;
    try {
      final wallet = AppScope.instance.walletController.forCurrency(currency);
      if (!wallet.available) return false;
      final balance = await wallet.loadBalance();
      return Money.fromLegacyMajor(balance, currency).amountMinor <
          Money.fromLegacyMajor(total, currency).amountMinor;
    } catch (_) {
      return false;
    }
  }

  /// R-O2: an edit refused as stale changed nothing; its key is dropped so
  /// the rider's next try is a new request on the trip as it is now. The
  /// screen reads the ride again.
  bool _staleEdit(Object error, MutationAttempt mutation) {
    if (error is! ApiError || !error.isVersionMismatch) return false;
    mutation.reset();
    ride.observeProjection(error.projection);
    final id = ownedRideId;
    if (id != null) {
      unawaited(
        _realtime.reconnectAndResync(id).catchError((Object resyncError) {
          AppLog.warning(
            'ride.edit.resync_failed',
            extra: {'rideId': id, 'error': resyncError.toString()},
          );
        }),
      );
    }
    return true;
  }

  /// The price and car class of a live [event], whatever the ordering
  /// verdict on its status: only an older trip is ignored.
  void _takeEventPrice(RideRealtimeEvent event) {
    if (_assigned) return;
    final price = TripPrice.ofEvent(event, currency: currency);
    if (price == null || !price.shownAt(event.status)) return;
    if (event.version == null &&
        ride.isOlderTrip(event.tripId, event.sequence)) {
      return;
    }
    unawaited(
      _takePrice(price)
          .then((changed) {
            if (changed) _onTick?.call(elapsedSeconds);
          })
          .catchError((Object error) {
            AppLog.warning(
              'ride.price.save_failed',
              extra: {'rideId': event.tripId, 'error': error.toString()},
            );
          }),
    );
  }

  /// The raise was made: the rider reads what they pay now.
  void _sayOfferUpdated() {
    _bumpDismissed = true;
    _bumpOpened = false;
    offerConfirmation = L10n.current.offerUpdatedTo(
      formatMoney(Money.fromLegacyMajor(payPrice, currency)),
    );
    editFeedback = offerConfirmation;
  }

  /// This search shows and saves [price] from now on, and everything that
  /// counts from it (the raise and its limit, the ride page, "Try again")
  /// does too. False when nothing changed: the same price, or an older trip.
  /// [discountMinor]: see [TripPrice.onto].
  Future<bool> _takePrice(TripPrice price, {int? discountMinor}) async {
    final current = _snapshot;
    if (current == null || _cancelled || _terminated || _disposed) {
      return false;
    }
    if (ride.isOlderTrip(current.rideId, price.version)) return false;
    final updated = price.onto(current, discountMinor: discountMinor);
    ride.observeTripPrice(price);
    if (TripPrice.same(updated, current)) return false;
    _snapshot = updated.copyWith(
      status: ride.status.isSearching ? ride.status : current.status,
      savedAt: DateTime.now(),
    );
    // "Updated offer" names the price of the moment it was said.
    offerConfirmation = null;
    if (_lostRaiseMinor case final int made
        when updated.fare.amountMinor >= made) {
      _lostRaiseMinor = null;
      _priceMutation.reset();
      editFeedback = null;
      // Another fare or car than the raise makes: more happened than the
      // raise, so only the false words go away.
      if (updated.fare.amountMinor == made &&
          updated.categoryId == current.categoryId) {
        _sayOfferUpdated();
      }
      onLostRaiseMade?.call();
    }
    await _store.save(_snapshot!);
    return true;
  }
}
