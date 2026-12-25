// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: Book, the booking lock and Back.
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideBookingFlow on _SelectRideState {
  void _releaseBookingLock() {
    _bookingInFlight = false;
    _preferredHidden = false;
    if (!mounted) return;
    setState(() {});
    if (_selection.takeBookingModeRequote()) _catalogRequoteDeferred = true;
    if (_catalogRequoteDeferred) {
      _catalogRequoteDeferred = false;
      unawaited(_loadQuotes());
      return;
    }
    // fastDispatch.clients (R1): a busy retry that fell due while the
    // booking held the screen runs now.
    if (_busyRequote == null &&
        _selection.busyRetry.nextWait != null &&
        _appInForeground) {
      unawaited(_loadQuotes());
      return;
    }
    if (_expiryRequote == null) _scheduleExpiryRequote(requoteSpent: true);
  }

  void _onRoutePop(bool didPop, Object? _) {
    if (!didPop) return;
    _releaseRouteWork();
  }

  void _book() {
    if (_bookingInFlight) return;

    final selected = _selectedRideOrNull;
    if (selected == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.noRideCategory)));
      return;
    }
    if (!_selection.quoteIsAvailable(selected.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.priceUnavailableRefreshing)),
      );
      unawaited(_loadQuotes());
      return;
    }
    if (_walletCannotPay(_priceFor(selected))) return;

    _bookingInFlight = true;
    // What is shown is what is ordered.
    _profile.cancelWaiting();
    setState(() {});
    if (_selection.bookingMode == BookingMode.scheduled) {
      _bookScheduled();
      return;
    }
    _bookNow();
  }
}
