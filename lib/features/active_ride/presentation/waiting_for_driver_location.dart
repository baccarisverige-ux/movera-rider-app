part of 'waiting_for_driver.dart';

/// Contract v0.18.144 (owner 2026-11-20; approved mockup screens 6 + 7):
/// while the driver comes, the adjust-pickup banner (not once he has
/// arrived: [_pickupEditable]; only within the trip's
/// `maxPickupMoveMeters`, the existing `PATCH { pickup }`) and the rider's
/// "Share my location" switch.
extension _WaitingLocation on _WaitingForDriverState {
  bool get _driverComing => switch (_tracking.status) {
    RideStatus.driverAssigned ||
    RideStatus.driverArriving ||
    RideStatus.driverWaiting => true,
    _ => false,
  };

  Widget _locationTools(MatchedDriver? driver) {
    if (!_driverComing) return const SizedBox.shrink();
    // LOC-6b: a ride booked for a guest (guestName). The phone in hand is
    // the booker's: no "you are X m from your pickup" (it would move the
    // guest's pickup to the booker) and no "Share my location" (the driver
    // would drive to the booker). The name can arrive later (read back
    // from the server): _onGuestNames builds again.
    if (GuestNames.instance.of(_rideId) != null) {
      return const SizedBox.shrink();
    }
    return RideLocationTools(
      tripId: _rideId,
      phase: AdjustPickupPhase.driverComing,
      pickup: GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude),
      bookedPickup: _bookedPickup,
      maxMoveMeters:
          _tracking.terms?.maxPickupMoveMeters ??
          _zoneConfig?.maxPickupMoveMeters,
      driverName: driver?.firstName,
      settings:
          _liveLocation ??
          _zoneConfig?.liveLocation ??
          const LiveLocationSettings(),
      senders: liveLocationSenders(AppScope.instance.api),
      onAdjust: _adjustPickupTo,
      // Contract: no banner once the driver has arrived (pickup fixed).
      bannerAllowed: _pickupEditable,
      watch: phoneRideFixWatch,
      ask: _askShareOnce,
      request: requestRideLocation,
      preciseOff: () => const LocationRepository().isApproximateOnly(),
      stillComing: () =>
          mounted &&
          _driverComing &&
          !RiderModeration.current.value.blocksRiding &&
          GuestNames.instance.of(_rideId) == null,
    );
  }

  /// Owner 2026-12-24: "Share your location", asked once. Only its buttons are
  /// an answer; closed in another way it comes again on the next ride.
  Future<ShareAnswer> _askShareOnce() async {
    if (!mounted || _leaving || _modalHandoffInProgress || !_routeIsCurrent) {
      return ShareAnswer.later;
    }
    // The driver stands outside and he was not told yet: that sheet first.
    if (_tracking.status == RideStatus.driverWaiting && !_arrivalAnnounced) {
      return ShareAnswer.later;
    }
    _shareAskClosed = false;
    final answer = await askShareLocation(
      context,
      always: true,
      onRoute: (route) => _shareAskRoute = route,
    );
    _shareAskRoute = null;
    if (_shareAskClosed) return ShareAnswer.later;
    return switch (answer) {
      true => ShareAnswer.yes,
      false => ShareAnswer.no,
      null => ShareAnswer.closed,
    };
  }

  /// The driver arrived, the ride moved on or ended, or another page is
  /// asked for while the question is open: it goes, unanswered.
  void _closeShareAsk() {
    final route = _shareAskRoute;
    if (route == null) return;
    _shareAskRoute = null;
    _shareAskClosed = true;
    closeRouteByReference(route);
  }

  /// The one way this screen moves a pickup (the banner and "Move pickup"):
  /// beside an airport's terminal the move names it.
  PickupMoveController get _pickupMover =>
      widget.pickupMove ??
      PickupMoveController(
        api: AppScope.instance.api,
        session: AppScope.instance.ride,
        airportAt: AppScope.instance.airports.at,
      );

  Future<bool> _adjustPickupTo(GeoPoint to) async {
    final rideId = _rideId;
    if (rideId == null) return false;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final address = await bookingPickupAddress(
      label: '',
      position: LatLng(to.latitude, to.longitude),
      reverse: (p) => AppScope.instance.geocoding.reverse(
        GeoPoint(p.latitude, p.longitude),
      ),
    );
    try {
      final projection = await _pickupMover.move(
        tripId: rideId,
        address: address,
        to: to,
        bookedPickup: _bookedPickup,
        maxMeters:
            _tracking.terms?.maxPickupMoveMeters ??
            _zoneConfig?.maxPickupMoveMeters,
      );
      if (!mounted) return false;
      final pickup = projection['pickup'];
      _applyMovedPickup(
        address: pickup is Map && pickup['address'] is String
            ? pickup['address'] as String
            : address,
        lat: pickup is Map && pickup['lat'] is num
            ? (pickup['lat'] as num).toDouble()
            : to.latitude,
        lng: pickup is Map && pickup['lng'] is num
            ? (pickup['lng'] as num).toDouble()
            : to.longitude,
      );
      return true;
    } on PickupMoveException catch (error) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
      return false;
    }
  }
}
