part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

// The map bits and the search panel body of [FindingDrivers] (Rule 25
// split, no behaviour change).
/// v0.18.169: the same stops at the same places, in the same order.
bool _sameStopPlaces(List<RouteStop> a, List<RouteStop> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].latitude != b[i].latitude || a[i].longitude != b[i].longitude) {
      return false;
    }
  }
  return true;
}

extension _FindingDriversMapPanel on _FindingDriversState {
  /// Owner 2026-12-10 (map cars): a new answer of nearby cars: each car
  /// drives (or fades) to its new place over the time since the last one;
  /// new cars fade in, gone cars fade out ([CarFleet]).
  void _feedSearchCars() => _searchFleet.feed([
    for (final vehicle in _match.nearby)
      (
        key: vehicle.id,
        at: GeoPoint(vehicle.latitude, vehicle.longitude),
        heading: vehicle.bearing,
        trail: null,
      ),
  ], origin: GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude));

  /// The search tick: new nearby cars move on the map.
  void _nearbyOnTick() {
    final nearbyKey = Object.hashAll(
      _match.nearby.map((vehicle) => '${vehicle.id}:${vehicle.latitude}'),
    );
    if (nearbyKey == _nearbyPaintKey) return;
    _nearbyPaintKey = nearbyKey;
    _feedSearchCars();
    _loadMapBits();
    _mapBits.value++;
  }

  void _paintSearchCars() {
    if (!mounted) return;
    _loadMapBits();
    _mapBits.value++;
  }

  /// rider-u61: on the web the car bitmap comes turned (the plugin ignores
  /// rotation there).
  Marker _nearbyMarker(String id, GeoPoint at, CarPose pose) {
    final look = MoveraVehicleMarker.look(
      _driverCar,
      pose.heading,
      onReady: () {
        if (mounted) setState(_loadMapBits);
      },
    );
    return Marker(
      markerId: MarkerId('nearby-$id'),
      position: LatLng(at.latitude, at.longitude),
      rotation: look.rotation,
      alpha: pose.alpha,
      flat: true,
      anchor: const Offset(0.5, 0.5),
      icon:
          look.icon ??
          BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
    );
  }

  void _loadMapBits() {
    final routePoints = _roadRoutePoints;
    final rider = _riderMarkers();
    final adjust = _adjustMarker();
    _markers = {
      // Owner 2026-11-23: the pickup pin is locked; in the edit mode the
      // centred pin stands in for it.
      if (_riderPuck != null && !_editingPickup)
        Marker(
          markerId: const MarkerId('pickup'),
          position: _pickupPosition,
          infoWindow: InfoWindow(title: _pickupAddress),
          icon: _riderPuck!,
          anchor: _pinAnchor,
        ),
      ...routeStopMarkers(_stops),
      Marker(
        markerId: const MarkerId('destination'),
        position: _destinationPosition,
        infoWindow: InfoWindow(title: _destinationAddress),
        icon:
            _destinationPin ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        anchor: _pinAnchor,
      ),
      for (final car in _searchFleet.poses())
        _nearbyMarker(car.key, car.at, car.pose),
      ...rider,
      ?adjust,
    };
    // A14: the road through every stop, straight through them until then.
    // v0.18.169: in the Movera colours only (#12201C, #2FBF5B).
    _polylines = styledRoute(
      resolvedRoutePolyline(
        id: 'route',
        // route-eta-2026-12-01 (owner: never a straight line): no road line
        // yet = no line (was: straight through the stops until then).
        points: routePoints != null && routePoints.length >= 2
            ? routePoints
            : const <LatLng>[],
        color: RiderRouteStyle.moveraGreen,
      ),
      casing: RiderRouteStyle.moveraInk,
      colorAt: RiderRouteStyle.moveraAt,
    );
  }

  Future<void> _prepareMapVisuals() async {
    final eta = widget.etaMinutes;
    // v0.18.163: the server's trip time when the quote carried one.
    // route-eta-2026-12-01 (Fable review): arrive-by only from the server's
    // trip time; without it the drop-off pin is the plain pin.
    final tripMinutes = widget.tripMinutes;
    final icons = await Future.wait<BitmapDescriptor>([
      // While searching the pins carry the estimate; the live driver ETA
      // takes over once a driver is found.
      eta == null
          ? RouteEndpointMarker.createIcon(pickup: true)
          : RouteTimeMarker.createIcon(
              pickup: true,
              label: context.l10n.minLineBreak('$eta'),
            ),
      MoveraVehicleMarker.createIcon(),
      eta == null || tripMinutes == null
          ? RouteEndpointMarker.createIcon(pickup: false)
          : RouteTimeMarker.createIcon(
              pickup: false,
              label: context.l10n.arriveBy(
                clockTime(
                  DateTime.now().add(Duration(minutes: eta + tripMinutes)),
                ),
              ),
            ),
    ]);
    if (!mounted) return;
    _riderPuck = icons[0];
    _destinationPin = icons[2];
    _driverCar = icons[1];
    _pinAnchor = eta == null || tripMinutes == null
        ? const Offset(0.5, 0.5)
        : RouteTimeMarker.anchor;
    _loadMapBits();
    setState(() {});
  }

  /// v0.18.169 (contract.json#riderTripRouteLine): the trip view's line
  /// kept with this ride (RideSnapshot.routePolyline), while the map shows
  /// the same pickup, stops and drop-off; null after any route change.
  String? get _tripRouteLine {
    final ride = _match.ownershipSnapshot;
    final line = ride?.routePolyline;
    if (ride == null || line == null) return null;
    if (ride.pickupLat != _pickupPosition.latitude ||
        ride.pickupLng != _pickupPosition.longitude ||
        ride.destinationLat != _destinationPosition.latitude ||
        ride.destinationLng != _destinationPosition.longitude ||
        !_sameStopPlaces(ride.stops, _stops)) {
      return null;
    }
    return line;
  }

  Future<void> _refreshRoadRoute() async {
    final from = _pickupPosition;
    final stops = _stops;
    final to = _destinationPosition;
    final route = await roadTripLine(
      from: from,
      stops: stops,
      to: to,
      tripLine: _tripRouteLine,
    );
    if (!mounted || route == null) return;
    // rider-35: the route changed while this answer was on its way; the
    // newer request draws the line.
    if (from != _pickupPosition ||
        to != _destinationPosition ||
        !identical(stops, _stops)) {
      return;
    }
    _roadRoutePoints = route.points;
    _roadApproximate = route.approximate;
    _loadMapBits();
    setState(() {});
    _fitRoute();
  }

  /// Owner 2026-11-30: the popup shows (sheet down, map full screen) or not.
  bool get _popupOn =>
      _popupUntil != null &&
      _upgrade != null &&
      !_upgrade!.isRaise &&
      !_editingPickup &&
      !_mapParked;

  /// Point 18: how much of the map's lower edge the sheet covers now (the
  /// cards that stand there while it is away: [_covers]).
  double _coveredBelow(MediaQueryData media) {
    if ((_editingPickup || _sheetAway) && _covers.any) return 0;
    final sheet = _sheetController.hasClient
        ? _sheetController.metrics?.offset
        : null;
    return sheet ?? _smallSheet(media);
  }

  /// The note stands over Google's logo and its free space, never on it.
  Widget _approximateBadge(MediaQueryData media, double rest) =>
      ListenableBuilder(
        listenable: Listenable.merge([_sheetController, _covers]),
        builder: (_, child) => Positioned(
          left: 12,
          bottom: math.max(
            rest,
            math.max(_coveredBelow(media), _covers.covered) +
                LogoOverSheet.under +
                LogoOverSheet.logoHeight +
                LogoOverSheet.around,
          ),
          child: child!,
        ),
        child: const ApproximateRouteBadge(),
      );

  /// The upgrade popup is gone and the sheet stands in its place again.
  void _sheetIsBack() {
    if (mounted && !_popupOn && _sheetAway) setState(() => _sheetAway = false);
  }

  /// Owner 2026-11-30 ("Keep map zoom like that by default"): the whole
  /// route above the sheet and below the top buttons; again after the map
  /// size changed (popup shown or closed).
  void _fitRoute() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = _mapController;
      if (!mounted || controller == null || _mapParked || _editingPickup) {
        return;
      }
      final media = MediaQuery.of(context);
      final points =
          _roadRoutePoints ??
          [
            _pickupPosition,
            ..._stops.map((s) => LatLng(s.latitude, s.longitude)),
            _destinationPosition,
          ];
      if (points.isEmpty) return;
      final band = _freeBand(media);
      debugRouteFits++;
      debugLastFitBottom = band.sheet;
      // Owner build 52 ("the zoom in/out is not perfect"): one eased move of
      // a fixed 400 ms (reference: ~350-400 ms ease) instead of the
      // platform's own animateCamera timing.
      // Not measured yet: the map box is the whole screen.
      final pose = findingRoutePose(
        points: points,
        size: mapViewOf(controller).size ?? media.size,
        topObstruction: band.top,
        bottomObstruction: band.bottom,
      );
      if (pose == null) return;
      _easeSearchTo(controller, pose);
    });
  }

  void _easeSearchTo(GoogleMapController controller, CameraPosition pose) =>
      unawaited(
        easeCameraTo(
          controller,
          pose,
          duration: const Duration(milliseconds: 400),
        ).catchError((Object _) {}),
      );

  /// What covers the map box above and below, and the sheet's own height.
  ({double top, double bottom, double sheet}) _freeBand(MediaQueryData media) {
    // The popup card (about 190), else the sheet where it rests now
    // (owner reference 2026-12-04: map padding = sheet height).
    final sheetNow = _sheetController.hasClient
        ? _sheetController.metrics?.offset
        : null;
    final sheet = _popupOn
        ? media.padding.bottom + 24 + 200
        : math.min(sheetNow ?? _smallSheet(media), media.size.height * 0.75);
    // Over a high sheet the map box stands up by [lift]: the same place on
    // the screen.
    final lift = LogoOverSheet.lift(sheet, media.size.height);
    return (
      top: media.padding.top + 64 + lift,
      bottom: sheet - lift,
      sheet: sheet,
    );
  }

  /// The My location button of the search: the pickup, no closer than the
  /// search stands ([searchMaxZoom]).
  void _showPickup() {
    final controller = _mapController;
    if (controller == null || _mapParked) return;
    final media = MediaQuery.of(context);
    final band = _freeBand(media);
    _easeSearchTo(
      controller,
      searchPoseAt(
        _pickupPosition,
        topObstruction: band.top,
        bottomObstruction: band.bottom,
      ),
    );
  }

  /// Deep-fix 2026-11-02: the admin's search step (Dispatch › search
  /// steps) as the server sent it: its message, and for keep_waiting the
  /// Keep waiting / Stop answer.
  Widget _searchStepCard(TripSearchStep step) {
    final l10n = context.l10n;
    final message = step.message.isNotEmpty
        ? step.message
        : step.asksKeepWaiting
        ? l10n.searchStepKeepWaitingFallback
        : l10n.searchStepBusyFallback;
    return Container(
      key: ValueKey('search-step-${step.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7EBEE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            message,
            key: const ValueKey('search-step-message'),
            style: searchText(
              size: 14,
              weight: FontWeight.w600,
              color: const Color(0xFF1F2A30),
            ),
          ),
          if (step.asksKeepWaiting) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('search-step-stop'),
                    onPressed: _match.keepWaitingInFlight
                        ? null
                        : () => _answerStep(wait: false),
                    child: Text(
                      l10n.searchStepStop,
                      style: searchText(size: 14, weight: FontWeight.w500),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('search-step-wait'),
                    onPressed: _match.keepWaitingInFlight
                        ? null
                        : () => _answerStep(wait: true),
                    child: Text(
                      l10n.keepWaiting,
                      style: searchText(size: 14, weight: FontWeight.w500),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Decision 96: the step's answer from the late words, as "Cancel free"
  /// and "Keep waiting" answered it. The sheet redraws at once (the words
  /// wait while the answer is on its way, and go when it is in), not on
  /// its next tick.
  void _answerLate({required bool wait}) {
    final answer = _answerStep(wait: wait);
    _panelRev.value++;
    unawaited(
      answer.whenComplete(() {
        if (mounted) _panelRev.value++;
      }),
    );
  }

  /// Decision 96: the search runs late: the server asks "keep waiting?"
  /// ([_LateSearch.step]) or the phone's own still-looking time passed.
  _LateSearch? get _lateSearch {
    final step = _match.searchStep;
    if (step != null && step.saysNews && step.asksKeepWaiting) {
      return _LateSearch(step);
    }
    if (_match.showStillLooking) return const _LateSearch(null);
    return null;
  }

  Widget _panelBody(double progress, String headline, String subtitle) {
    final l10n = context.l10n;
    final sheet = _zoneConfig?.searchingSheet ?? const SearchingSheetSettings();
    final lang = Localizations.localeOf(context).languageCode;
    final raiseSteps = _raiseSteps(_match.currency);
    final maxIncrease = _match.maxOfferPrice - _match.currentPrice;
    _syncGameActive();
    _liftLow();
    final late = _lateSearch;
    return SingleChildScrollView(
      key: const ValueKey('finding-panel-body'),
      // N4: the sheet's own scroll controller, so the drag is shared.
      primary: true,
      // job-rider-sheet-drag (owner 2026-12-04 "gets stuck"): the drag
      // counts from the finger-down point, so the sheet does not lose the
      // first 18 px (touch slop) and trail the finger for the whole drag.
      dragStartBehavior: DragStartBehavior.down,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Owner 2026-11-30 (contract v0.18.192 searchingSheet.sheet): no
          // radar picture; title, subtitle and a GREEN progress line.
          // Decision 96 (owner 2026-12-22, "Text only"): a late search is
          // the heading "Still looking" with Cancel and Keep searching as
          // plain words beside it; no card.
          if (late case final step?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: LateSearchHeading(
                sentence: switch (step) {
                  _LateSearch(step: final s?) when s.message.isNotEmpty =>
                    s.message,
                  // ANSWERS-G 21:12: no message of a step: the picture's
                  // short sentence.
                  _ => l10n.lateSearchShort,
                },
                onCancel: switch (step) {
                  _LateSearch(step: _?) =>
                    _match.keepWaitingInFlight
                        ? null
                        : () => _answerLate(wait: false),
                  _ => _confirmCancel,
                },
                onKeep: switch (step) {
                  _LateSearch(step: _?) =>
                    _match.keepWaitingInFlight
                        ? null
                        : () => _answerLate(wait: true),
                  _ => () {
                    _match.keepSearching();
                    _panelRev.value++;
                  },
                },
              ),
            )
          else ...[
            // L-SEARCH-LARGE-CUTS: at text 3.12 the 22 pt French headline
            // was taller than the sheet at its highest (588 pt on 320 x 568)
            // and was never seen whole. A title grows to twice its size at
            // most; the words under it grow as the rider asks.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  headline,
                  style: searchText(
                    size: 21.5,
                    weight: FontWeight.w700,
                    spacing: -.65,
                    color: const Color(0xFF111111),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                subtitle,
                style: searchText(
                  size: 14,
                  spacing: -.12,
                  color: const Color(0xFF666666),
                ),
              ),
            ),
          ],
          if (_match.offerConfirmation != null) ...[
            const SizedBox(height: 10),
            Text(
              _match.offerConfirmation!,
              style: searchText(
                size: 13,
                weight: FontWeight.w600,
                color: const Color(0xFF2D5878),
              ),
            ),
          ],
          const SizedBox(height: 12),
          // job-rider-sheet-drag: only the line follows the 1 s tick.
          ValueListenableBuilder<int>(
            valueListenable: _tick,
            builder: (context, _, _) => SearchProgressLine(
              value: (_match.elapsedSeconds / 90).clamp(0.08, 0.86),
            ),
          ),
          const SizedBox(height: 14),
          SearchAddressCard(
            category: rideNameFor(widget.rideType),
            meetAt: l10n.meetAt(placeWithoutPostcode(_pickupAddress)),
            payLine: _payName.line(l10n),
            onAddStop: RiderModeration.noRideChanges
                ? null
                : () => unawaited(_changeRoute(null, RouteChangeEntry.newStop)),
            onMenu: _openDetails,
          ),
          // "Add money for faster pickup" (owner 2026-12-22): one closed box
          // under the address card while the raise step is active.
          // Job 15 (B10): no row when no step fits under the limit.
          if (!RiderModeration.noRideChanges &&
              (_match.showPriceBump || _match.showRaiseEntry) &&
              RaiseBidRow.usable(raiseSteps, maxIncrease)) ...[
            const SizedBox(height: 16),
            RaiseBidRow(
              key: _raise.row,
              steps: raiseSteps,
              stepLabel: (step) =>
                  '+${formatMoney(Money.fromLegacyMajor(step, _match.currency))}',
              maxIncrease: maxIncrease,
              busy: _match.editInFlight,
              onOpened: _roomForRaise,
              onRaise: (step) => _raiseOffer(_match.confirmPriceIncrease(step)),
            ),
          ],
          // Decision 96: a step that asks "keep waiting?" is the late
          // heading above, not a card; other news stays a card.
          if (_match.searchStep case final step?
              when step.saysNews && !step.asksKeepWaiting) ...[
            const SizedBox(height: 16),
            _searchStepCard(step),
          ],
          const SizedBox(height: 16),
          // Owner 2026-11-30: the cards as a Smart Stack (safety first).
          // Owner 2026-12-03: Movera Race plays inside the game card.
          KeyedSubtree(
            key: _raceCardStackKey,
            child: MoveraRaceInCard(
              race: _race,
              stackKey: _raceCardStackKey,
              stack: SearchingCardStack(
                key: const ValueKey('finding-card-stack'),
                cards: _shownCards(sheet),
                lang: lang,
                autoAdvanceSeconds: sheet.autoAdvanceSeconds,
                swipeBlocked: _race.capturing,
                onAction: _cardAction,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Decision 96: a late search, with the server's keep-waiting step or
/// without one (the phone's still-looking time).
class _LateSearch {
  const _LateSearch(this.step);
  final TripSearchStep? step;
}
