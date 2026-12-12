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
    final rider = _riderMarker();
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
      ?rider,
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
      final mapHeight = media.size.height;
      // The popup card (about 190), else the sheet where it rests now
      // (owner reference 2026-12-04: map padding = sheet height).
      final sheetNow = _sheetController.hasClient
          ? _sheetController.metrics?.offset
          : null;
      final bottom = _popupOn
          ? media.padding.bottom + 24 + 200
          : math.min(sheetNow ?? _smallSheet(media), media.size.height * 0.75);
      debugRouteFits++;
      debugLastFitBottom = bottom;
      final fit = findingRouteFit(
        points: points,
        viewportHeight: mapHeight,
        topObstruction: media.padding.top + 64,
        bottomObstruction: bottom,
      );
      // Owner build 52 ("the zoom in/out is not perfect"): one eased move of
      // a fixed 400 ms (reference: ~350-400 ms ease) instead of the
      // platform's own animateCamera timing.
      final size = mapViewOf(controller).size;
      final pose = size == null
          ? null
          : tiltedFitCamera(
              southwest: fit.bounds.southwest,
              northeast: fit.bounds.northeast,
              width: size.width,
              height: size.height,
              padding: fit.padding,
              maxZoom: routeFitMaxZoom,
              tilted: false,
            );
      unawaited(
        (pose != null
                ? easeCameraTo(
                    controller,
                    pose,
                    duration: const Duration(milliseconds: 400),
                  )
                : controller.animateCamera(
                    CameraUpdate.newLatLngBounds(fit.bounds, fit.padding),
                  ))
            .catchError((Object _) {}),
      );
    });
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
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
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
                    child: Text(l10n.searchStepStop),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('search-step-wait'),
                    onPressed: _match.keepWaitingInFlight
                        ? null
                        : () => _answerStep(wait: true),
                    child: Text(l10n.keepWaiting),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _panelBody(double progress, String headline, String subtitle) {
    final l10n = context.l10n;
    final sheet = _zoneConfig?.searchingSheet ?? const SearchingSheetSettings();
    final lang = Localizations.localeOf(context).languageCode;
    // PROMOTIONS price (0.18.213): what the rider pays, the trip's fare
    // less its Movera discount; the fare itself without one (as before).
    final price = formatMoney(
      Money.fromLegacyMajor(_match.payPrice, _match.currency),
    );
    _syncGameActive();
    return SingleChildScrollView(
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
          if (FindingDrivers.debugSheetLook case final look?
              when look != SearchingSheetLook.shortText) ...[
            ..._compactSheetTop(
              look,
              headline: headline,
              subtitle: subtitle,
              price: price,
            ),
          ] else ...[
            // Owner 2026-11-30 (contract v0.18.192 searchingSheet.sheet): no
            // radar picture; title, subtitle and a GREEN progress line.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _shortText ? _shortTitle : headline,
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF111111),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _shortText ? l10n.searchCheckingNearby : subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: const Color(0xFF666666),
                ),
              ),
            ),
            if (_match.offerConfirmation != null) ...[
              const SizedBox(height: 10),
              Text(
                _match.offerConfirmation!,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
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
            // "Höj ditt bud": one small closed row while the raise step is
            // active (as before); "Snabbare upphämtning" is popup only.
            if (_match.showPriceBump || _match.showRaiseEntry) ...[
              RaiseBidRow(
                priceText: price,
                shortLabel: _shortText ? _fasterPickup : null,
                steps: _raiseSteps(_match.currency),
                stepLabel: (step) =>
                    '+${formatMoney(Money.fromLegacyMajor(step, _match.currency))}',
                maxIncrease: _match.maxOfferPrice - _match.currentPrice,
                busy: _match.editInFlight,
                onRaise: (step) =>
                    _raiseOffer(_match.confirmPriceIncrease(step)),
              ),
              const SizedBox(height: 12),
            ],
            SearchAddressCard(
              category: rideNameFor(widget.rideType),
              meetAt: _shortText
                  ? _shortPickup
                  : l10n.meetAt(_shortPlace(_pickupAddress)),
              payLine: l10n.searchPayInCarLine(price),
              onAddStop: () =>
                  unawaited(_changeRoute(null, RouteChangeEntry.newStop)),
              onMenu: _openDetails,
            ),
          ],
          if (_match.searchStep case final step?) ...[
            const SizedBox(height: 16),
            _searchStepCard(step),
          ],
          if (_match.showStillLooking &&
              !(_match.searchStep?.asksKeepWaiting ?? false)) ...[
            const SizedBox(height: 16),
            StillLookingCard(
              onKeepSearching: () {
                _match.keepSearching();
                setState(() {});
              },
              onCancel: _confirmCancel,
            ),
          ],
          const SizedBox(height: 16),
          // Owner 2026-11-30: the cards as a Smart Stack (safety first).
          // Owner 2026-12-03: Movera Race plays inside the game card.
          if (_shortText)
            // Owner 2026-12-12: Uber-size cards, today's swipe.
            SearchingBigCarousel(
              cards: sheet.shown,
              lang: lang,
              onAction: _cardAction,
            )
          else
            KeyedSubtree(
              key: _raceCardStackKey,
              child: MoveraRaceInCard(
                race: _race,
                stackKey: _raceCardStackKey,
                stack: SearchingCardStack(
                  key: const ValueKey('finding-card-stack'),
                  cards: sheet.shown,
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
