part of 'waiting_for_driver.dart';

extension _WaitingSheet on _WaitingForDriverState {
  /// Headline for the sheet: the stage name during the trip (T20, boss Q1
  /// 27 Dec: "Ride in progress" as in the approved picture, "Approaching
  /// destination" near the end), and the driver's ETA to the pickup before
  /// it.
  String _headlineFor(DriverEta? eta, RideStatus status) {
    // N10: once the trip is over the sheet behind the end sheet says how it
    // ended, never the driver's last distance ("Driver is almost there").
    if (status.isTerminal && !status.isCompletedSurface) {
      return RideTerminalStateSpec.fromStatus(status).title;
    }
    // Owner 2026-11-30 (arrived-final-v6.png): "Föraren är här".
    if (status == RideStatus.driverWaiting) return context.l10n.arrivedTitle;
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
    final low = _collapsedSheet(media);
    final mid = _minSheet(media);
    return ((_sheetOffset(media) - low) / (mid - low)).clamp(0.0, 1.0);
  }

  /// Owner 2026-11-30 ("Now build all"): the green line of each stage
  /// (searching → on the way → here → on trip); a stage marker, not a timer.
  double _stageProgress(RideStatus status) => switch (status) {
    RideStatus.driverWaiting => 1.0,
    RideStatus.driverArriving => 0.7,
    _ when DriverEta.isInTrip(status) => 0.6,
    _ => 0.35,
  };
}
