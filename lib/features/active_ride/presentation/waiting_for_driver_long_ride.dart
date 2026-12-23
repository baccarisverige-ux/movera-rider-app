// ignore_for_file: invalid_use_of_protected_member
part of 'waiting_for_driver.dart';

/// Plan job 21: the longer-ride question on the ride screen.
extension _WaitingLongRide on _WaitingForDriverState {
  void _onLongRide(String rideId) {
    final question = _tracking.longRide;
    if (_longRide == null && question == null) return;
    // The first word of it: the sheet below gets the controller to follow.
    if (_longRide == null && mounted) setState(() {});
    (_longRide ??= LongRidePrompt(
      controller: LongRideController(
        api: _ride.api,
        tripId: rideId,
        observe: AppScope.instance.ride.observeProjection,
      ),
      context: () => mounted ? context : null,
      mayShow: () =>
          mounted &&
          _isInTrip &&
          !_leaving &&
          !_completedOpened &&
          !_routeEditOpen &&
          !_modalHandoffInProgress &&
          _routeIsCurrent,
      onEnd: _endFromLongRide,
      onEnded: _showEndedFromLongRide,
      pushes: AppScope.instance.push.foregroundMessages,
    )).update(question, onBoard: _isInTrip);
  }

  /// "End the ride" of the question: the same end-early as the normal
  /// button, but never kept for later (Fable 2, 2026-12-22): sent after a
  /// lost connection it could end a ride the rider let go on.
  Future<LongRideEnd> _endFromLongRide() async {
    if (_leaving) return LongRideEnd.refused;
    setState(() => _leaving = _cancelInFlight = true);
    final driven = _tracking.drivenMeters;
    RideCancelOutcome result;
    try {
      result = await _ride.endNow(drivenMeters: driven > 0 ? driven : null);
    } catch (error, stack) {
      AppScope.instance.crashes.record(
        error,
        stack,
        rideId: _rideId,
        operation: 'ride.end_from_long_ride',
      );
      result = RideCancelOutcome.unsent;
    }
    if (result == RideCancelOutcome.confirmed) return LongRideEnd.done;
    if (!mounted) return LongRideEnd.refused;
    setState(() => _leaving = _cancelInFlight = false);
    if (result == RideCancelOutcome.unsent) {
      _replayLiveStatus();
      return LongRideEnd.offline;
    }
    _showCancelProblem(result);
    _replayLiveStatus();
    return LongRideEnd.refused;
  }

  Future<void> _showEndedFromLongRide() async {
    if (!mounted) return;
    _cancelInFlight = false;
    _tracking.dispose();
    await _parkMapForStageChange();
    if (!mounted) return;
    final endedEarly = _ride.endedEarly;
    if (endedEarly == null) return RideNavigator.home(context);
    _openEndedEarlySummary(endedEarly);
  }
}
