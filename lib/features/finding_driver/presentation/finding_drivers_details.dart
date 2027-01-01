part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

// The ride card's Ride details sheet and the feedback of a raised offer of
// [FindingDrivers] (Rule 25 split from finding_drivers.dart: moved word for
// word, no change in behaviour).
extension _FindingDriversDetails on _FindingDriversState {
  /// The ride's car class and wallet part now: an upgrade changes them, and
  /// so does the server's trip.
  String get _rideType => _match.ownershipSnapshot?.rideType ?? widget.rideType;
  int get _walletMinor =>
      _match.ownershipSnapshot?.walletAmountMinor ?? widget.walletAmountMinor;

  /// PROMOTIONS price: what the rider pays now (fare less the discount).
  Money get _shownPrice => Money.fromLegacyMajor(
    _match.currentPrice > 0
        ? _match.payPrice
        : TripDiscount.payMajor(
            widget.price,
            widget.moveraDiscountMinor,
            widget.currency,
          ),
    _match.currency,
  );

  /// "Couldn't update offer" goes away: the raise was made after all, and
  /// the rider reads the offer as it is now.
  void _onLostRaiseMade() {
    final bar = _raiseFailedBar;
    _raiseFailedBar = null;
    if (_match.editFeedback case final said?) {
      _showEditFeedback(success: true, fallback: said);
    } else {
      bar?.close();
    }
  }

  void _applyRouteChange(RideSnapshot? updated) {
    if (updated == null) return;
    _match.adoptRouteChange(updated);
    _pickupAddress = updated.pickupAddress;
    _pickupPosition = LatLng(updated.pickupLat, updated.pickupLng);
    _destinationAddress = updated.destinationAddress;
    _destinationPosition = LatLng(
      updated.destinationLat,
      updated.destinationLng,
    );
    _stops = List<RouteStop>.from(updated.stops);
    _roadRoutePoints = null;
    _loadMapBits();
    if (_mapReady) unawaited(_refreshRoadRoute());
  }

  /// The phone's back does nothing while the big card stands: only "I
  /// understand" closes it (owner 2026-12-24).
  bool _payNoteHolds() => _payNote.value;

  /// What must be seen is seen: another price, a question about the search,
  /// an offer that runs out, or the end takes the story away.
  void _syncPayNote() {
    if (!_payNote.value) return;
    final price = _match.currentPrice;
    if ((price > 0 && price != widget.price) ||
        _match.searchStep != null ||
        _match.cancelled ||
        _popupOn) {
      _payNote.value = false;
    }
  }

  Future<void> _raiseOffer(Future<bool> raise) async {
    final updated = await raise;
    if (!mounted) return;
    setState(() {});
    _showEditFeedback(
      success: updated,
      fallback: updated
          ? context.l10n.offerUpdated
          : context.l10n.editOfferFailed,
    );
  }

  void _showEditFeedback({required bool success, required String fallback}) {
    if (!mounted) return;
    final message = _match.editFeedback ?? fallback;
    // The rider closed the bank's check: nothing is said.
    if (message.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final bar = messenger.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
    if (success) return;
    _raiseFailedBar = bar;
    unawaited(
      bar.closed.then((_) {
        if (identical(_raiseFailedBar, bar)) _raiseFailedBar = null;
      }),
    );
  }

  /// The three dots on the ride card: the route screen with the current
  /// addresses, where the rider adjusts the pickup, the destination or
  /// the stops.
  /// v0.18.143 (approved mockup screen 2): the ride card's three dots open
  /// Ride details with the price; the pencils and "+" open the route
  /// screen. The pickup pencil shows only while no driver has accepted.
  Future<void> _openDetails() async {
    if (_pickupEditOpen || _leaving) return;
    final searching = _match.matchCount == 0;
    final fixed = RiderModeration.noRideChanges;
    _syncRaise();
    final price = RideDetailsValue(
      () => _shownPrice,
      // The page's own signs: what it shows changed, a driver accepted.
      Listenable.merge([_panelRev, _driverMatched, _raise.usable]),
    );
    await MoveraSheet.show<void>(
      context: context,
      builder: (sheet) => RideDetailsSheet(
        pickupAddress: _pickupAddress,
        destinationAddress: _destinationAddress,
        stops: _stops,
        rideType: _rideType,
        price: price.value.major,
        currency: price.value.currency,
        // The price follows the trip while the sheet is open.
        priceListenable: price,
        paymentMethod: _payment.label,
        notes: widget.notes,
        onCancelTrip: () {
          Navigator.pop(sheet);
          unawaited(_confirmCancel());
        },
        onEditPickup: searching && !fixed
            ? () => _changeRoute(sheet, RouteChangeEntry.pickup)
            : null,
        onEditDestination: fixed
            ? null
            : () => _changeRoute(sheet, RouteChangeEntry.destination),
        onAddStop: fixed
            ? null
            : () => _changeRoute(sheet, RouteChangeEntry.newStop),
        paymentListenable: _payment.labels,
        paymentOpening: _payOpening,
        onFasterPickup: () => _openRaise(sheet),
        fasterPickupOn: _raise.usable,
        onChangePayment: _searchEnded || fixed
            ? null
            : () => _changePayment(sheet),
      ),
    );
  }
}
