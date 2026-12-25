part of 'waiting_for_driver.dart';

extension _WaitingSheet on _WaitingForDriverState {
  /// The arrival time during the trip ("Arrive by 08:19"): the live ETA,
  /// else (G26 / G-S6, owner 2026-11-17) the planned time from the trip
  /// start, so the title does not jump when the first ETA arrives.
  String? _tripHeadline(DriverEta? eta, RideStatus status) {
    if (!DriverEta.isInTrip(status)) return null;
    final now = DateTime.now();
    final at = tripArrivalAt(
      status: status,
      liveSeconds: eta?.seconds,
      plannedFrom: _tripStartedAt ??= now,
      pickup: GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude),
      stops: [for (final s in _stops) GeoPoint(s.latitude, s.longitude)],
      destination: GeoPoint(
        _destinationPosition.latitude,
        _destinationPosition.longitude,
      ),
      now: now,
      plannedTripSeconds: _rideId == null
          ? null
          : LegRouteHub.tripSecondsOf(_rideId!),
    );
    return at == null ? null : context.l10n.arriveBy(clockTime(at));
  }

  /// Headline for the sheet: the arrival time during the trip, the stage
  /// name without an ETA, and the driver's ETA to the pickup before it.
  String _headlineFor(DriverEta? eta, RideStatus status) {
    // N10: once the trip is over the sheet behind the end sheet says how it
    // ended, never the driver's last distance ("Driver is almost there").
    if (status.isTerminal && !status.isCompletedSurface) {
      return RideTerminalStateSpec.fromStatus(status).title;
    }
    // Owner 2026-11-30 (arrived-final-v6.png): "Föraren är här".
    if (status == RideStatus.driverWaiting) return context.l10n.arrivedTitle;
    final live = _tripHeadline(eta, status);
    if (live != null) return live;
    if (DriverEta.isInTrip(status)) {
      return status == RideStatus.approachingDropoff
          ? context.l10n.approachingDestination
          : context.l10n.etaRideInProgress;
    }
    return eta?.headline(status: status) ?? context.l10n.driverFound;
  }

  double _sheetOffset(MediaQueryData media) {
    if (!_sheetController.hasClient) return _minSheet(media);
    return _sheetController.metrics?.offset ?? _minSheet(media);
  }

  /// 0 at the low stop, 1 from the middle stop up.
  double _openness(MediaQueryData media) {
    // The trip panel comes whole, not as its folded row.
    if (_tripRising && _isInTrip) return 1;
    final low = _collapsedSheet(media);
    final mid = _minSheet(media);
    return ((_sheetOffset(media) - low) / (mid - low)).clamp(0.0, 1.0);
  }

  /// Full content fades and slides in as the sheet rises from the low stop,
  /// staggered by [start] so it settles in layers.
  Widget _reveal(
    MediaQueryData media, {
    required double start,
    required Widget child,
  }) {
    // job-rider-sheet-drag (owner 2026-12-03): the fade follows the sheet
    // as a FadeTransition (repaint only, no rebuild per drag frame); the
    // pointer/semantics gate flips only when the half-open mark is crossed.
    double reveal() => Curves.easeOutCubic.transform(
      ((_openness(media) - start) / (1 - start)).clamp(0.0, 1.0),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: _revealOpen,
      builder: (context, open, child) => IgnorePointer(
        ignoring: !open,
        child: ExcludeSemantics(excluding: !open, child: child),
      ),
      child: FadeTransition(
        opacity: SheetDrivenValue(_sheetController, reveal),
        child: SheetDrivenShift(
          value: SheetDrivenValue(_sheetController, reveal),
          distance: 14,
          child: child,
        ),
      ),
    );
  }

  /// Owner 2026-11-30 ("Now build all"): the green line of each stage
  /// (searching → on the way → here → on trip); a stage marker, not a timer.
  double _stageProgress(RideStatus status) => switch (status) {
    RideStatus.driverWaiting => 1.0,
    RideStatus.driverArriving => 0.7,
    _ when DriverEta.isInTrip(status) => 0.6,
    _ => 0.35,
  };

  /// The in-trip panel; until pickup see [_WaitingHere].
  Widget _panel(MatchedDriver? driver) => RiderInTripPanel(
    headline: _tripHeadline(_tracking.eta, _tracking.status),
    destinationAddress: _destinationAddress,
    rideType: widget.rideType,
    paymentMethod: _payment.label,
    paymentName: _payName.name,
    walletAmountMinor: widget.walletAmountMinor,
    price: _price,
    currency: widget.currency,
    driver: driver,
    rideId: _rideId,
    status: _tracking.status,
    onOpenProfile: _openProfile,
    onCall: TripCallsOn.isOn(_rideId) ? _callDriver : null,
    // v0.18.9 (G7 decision 3): the destination and the stops change
    // on board too (the server prices it, the driver answers).
    // Owner 2026-11-23: the menu is always there (end-trip row).
    onMore: _openDetails,
    stopNote: _stops.isEmpty || _tracking.terms == null
        ? null
        : TripTermsLines.stopWaitLine(_tracking.terms!),
    // v0.18.108 (contract.json#autoArrive.stops, job C9b): the stop
    // wait stands still while the driver is away from the stop.
    stopPaused: _tracking.stopAway,
    // Lane B job 1 (v0.18.209): the amount to pay in the car.
    moveraCredit: _tracking.moveraCredit,
    payInCar: _tracking.payInCar,
    paidInCar: _payment.paidInCar,
    longRide: _longRide?.controller,
    onCancel: _confirmCancel,
  );
}
