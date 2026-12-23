part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

// The ride card's Ride details sheet and the feedback of a raised offer of
// [FindingDrivers] (Rule 25 split from finding_drivers.dart: moved word for
// word, no change in behaviour).
extension _FindingDriversDetails on _FindingDriversState {
  /// The phone's back closes the "Pay in the car" story first.
  bool _closePayNote() {
    final open = _payNote.value;
    _payNote.value = false;
    return open;
  }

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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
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
    await MoveraSheet.show<void>(
      context: context,
      builder: (sheet) => RideDetailsSheet(
        pickupAddress: _pickupAddress,
        destinationAddress: _destinationAddress,
        stops: _stops,
        rideType: widget.rideType,
        // PROMOTIONS price: what the rider pays (fare less the discount).
        price: _match.currentPrice > 0
            ? _match.payPrice
            : TripDiscount.payMajor(
                widget.price,
                widget.moveraDiscountMinor,
                widget.currency,
              ),
        currency: _match.currency,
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
