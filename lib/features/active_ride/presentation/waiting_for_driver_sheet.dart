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

  /// With very large text the header alone would fill the sheet: it then
  /// takes half of it at most and scrolls, so the panel under it (the
  /// driver, Safety Kit, cancel) can be reached.
  Widget _roomForPanel(MediaQueryData media, Widget header) {
    if (media.textScaler.scale(10) <= 15) return header;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: _minSheet(media) / 2),
      child: SingleChildScrollView(primary: false, child: header),
    );
  }

  Widget _fixedPickupHeader(
    MatchedDriver? driver,
    String headline,
    String subtitle,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline, style: waitingText(22, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: waitingText(14, color: const Color(0xFF5C656C)),
                ),
                const SizedBox(height: 12),
                SearchProgressLine(value: _stageProgress(_tracking.status)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          WaitingShareButton(
            rideId: _rideId,
            status: _tracking.status,
            driverShown: driver != null,
          ),
        ],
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

  Widget _panel(MatchedDriver? driver) {
    if (_isInTrip) {
      return RiderInTripPanel(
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

    return SingleChildScrollView(
      // The sheet's own scroll controller, so the drag is shared.
      primary: true,
      // job-rider-sheet-drag (owner 2026-12-04 "gets stuck"): the drag
      // counts from the finger-down point, so the sheet does not lose the
      // first 18 px (touch slop) and trail the finger for the whole drag.
      dragStartBehavior: DragStartBehavior.down,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Owner 2026-11-30 (v0.18.192 searchingSheet.sheet): no radar /
          // map animation at the top of any rider sheet (widget kept, unused).
          const SizedBox(height: 8),
          // v0.18.155 (contract.json#driverProfile, owner 2026-11-20 "Add
          // card like that"): the new card in the same place; a tap opens
          // the profile sheet. Zone switch off: the old block, as before.
          if (DriverProfileSettings.current.on)
            DriverOnWayCard(
              driver: driver,
              rideId: _rideId,
              onOpenProfile: _openProfile,
              onCall: TripCallsOn.isOn(_rideId) ? _callDriver : null,
              onMore: _moreAction,
            )
          else
            WaitingDriverCard(
              driver: driver,
              rideId: _rideId,
              onOpenProfile: _openProfile,
              onCall: TripCallsOn.isOn(_rideId) ? _callDriver : null,
              onMore: _moreAction,
            ),
          const SizedBox(height: 12),
          _locationTools(driver),
          if (_tracking.showPin) ...[
            TripPinCard(pin: _tracking.pickupPin!),
            const SizedBox(height: 12),
          ],
          // Row L-LIVE-CARD-RENEWAL-NOTE: the booked ride's card note.
          if (_cardRenewal case final renewal?) ...[
            CardRenewalNote(
              renewal: renewal,
              timeZone: widget.timeZone,
              // Pay in the car here only after the server's move.
              payInCarOffered: renewal.state == CardRenewal.movedToPayInCar
                  ? true
                  : null,
              onChange: () => _changePayment(context),
              onConfirm: _confirmRenewalCard,
            ),
          ],
          if (_waitingFeeCounter() case final counter?) ...[
            counter,
            const SizedBox(height: 12),
          ],
          WaitingRideDetailsCard(
            rideType: widget.rideType,
            pickupAddress: _pickupAddress,
            destinationAddress: _destinationAddress,
            inTrip: _isInTrip,
            paymentMethod: _payment.label,
            walletAmountMinor: widget.walletAmountMinor,
            price: _price,
            currency: widget.currency,
            onMore: _rideCardMore,
          ),
          if (_termsLines() case final lines?) ...[
            const SizedBox(height: 12),
            TripTermsNote(lines: lines),
          ],
          WaitingNotesAndPin(notes: widget.notes, rideId: _rideId),
          // Owner 2026-11-23: the games row at the bottom of this sheet too
          // (stops when the trip starts or ends).
          const SizedBox(height: 16),
          // Owner 2026-11-30 (decision 1): the same 3D card stack.
          RideSheetCardStack(
            rideId: _rideId,
            paymentName: _payName.name,
            onDetails: _openDetails,
            active: !_tracking.status.isTerminal,
          ),
        ],
      ),
    );
  }
}
