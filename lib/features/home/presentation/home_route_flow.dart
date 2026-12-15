part of 'home.dart';

// Rule 25 split (2026-11-07, no behaviour change): Home's booking route
// flow (destination tap, parked map, pickup picker, route and place
// pickers), moved out of home.dart unchanged.
extension _HomeRouteFlow on _HomeState {
  /// AIRPORT-TERMINAL: [address] at [at] is an enabled airport (its text
  /// names it, or it lies in its radius and names it): the airport screen
  /// opens and the chosen terminal comes back as (label, point). Null = no
  /// airport (or a terminal already picked); false = the rider closed it.
  Future<Object?> _airportTerminalFor(
    String address,
    LatLng at, {
    VoidCallback? beforeScreen,
  }) async {
    if (AirportPlaceMemory.pointIdAt(at.latitude, at.longitude) != null) {
      return null;
    }
    try {
      final repo = AppScope.instance.airports;
      final head = address.split(',').first.trim();
      final summary = airportOfResult(
        await repo.enabled(),
        head,
        address,
        GeoPoint(at.latitude, at.longitude),
      );
      if (summary == null) return null;
      final airport = await repo.airport(summary.airportId);
      if (airport == null || !mounted) return null;
      final near = airport.nearest(GeoPoint(at.latitude, at.longitude));
      beforeScreen?.call();
      final point = await Navigator.of(context).push<AirportPoint>(
        MaterialPageRoute(
          builder: (_) => AirportTerminalPage(
            airport: airport,
            initialPointId: near.pointId,
          ),
        ),
      );
      if (point == null) return false;
      return (
        '${airport.labelOf(point)}, ${airport.name}',
        LatLng(point.at.latitude, point.at.longitude),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveAddressFor(
    String target,
    String address, {
    String? customType,
    String? placeId,
  }) async {
    final resolved = await _normaliseAddress(address);
    if (resolved.isEmpty || !mounted) return;

    LatLng? resolvedPickupPosition;
    if (target == 'pickup') {
      if (resolved.toLowerCase() == 'current location') {
        resolvedPickupPosition = _gpsPickup;
      } else {
        final geocodedPickup = await _locationCtl.geocodeLatLng(resolved);
        if (geocodedPickup != null) {
          resolvedPickupPosition = geocodedPickup;
        }
      }
    }
    if (!mounted) return;

    // ignore: invalid_use_of_protected_member
    setState(() {
      _places.applyResolved(
        target: target,
        address: resolved,
        pickupPosition: resolvedPickupPosition,
        customType: customType,
        placeId: placeId,
      );
      if (target == 'destination') {
        AppScope.instance.destinationMemory.remember(address: resolved);
      }
    });
    await _persistAddressData();
    if (target == 'pickup' || target == 'destination') {
      await _moveMapToAddress(resolved);
    }
  }

  Future<void> _handleDestinationTap({String? initialRideId}) =>
      _runRouteFlow(() async {
        // Capture from the tap itself: anything typed before the field is
        // attached would otherwise be lost.
        final capture = EarlyInputCapture()..start();
        try {
          // Owner 2026-11-17 ("like the example"): the picker slides up out of
          // the bar at the tap; Home's sheet no longer expands first.
          await _showRouteAddressPicker(
            fromBar: true,
            initialField: 'destination',
            capture: capture,
            initialRideId: initialRideId,
          );
        } finally {
          capture.stop();
        }
      });

  /// RIDES-EXPAND (owner approved 2026-12-10): Rebook on a past ride in
  /// Activity > Rides. Home shows again, then Choose a ride opens with that
  /// ride's pickup and drop-off as a new ride now. A ride without saved
  /// points starts the usual Where to? flow.
  void _rebookFromActivity(Reservation ride) {
    _selectTab(HomeTabs.home);
    unawaited(() async {
      await Future<void>.delayed(HomeTabLayer.fade);
      if (!mounted) return;
      await _homeUncovered();
      if (!mounted) return;
      final from = ride.pickup;
      final to = ride.destination;
      if (from.lat == null ||
          from.lng == null ||
          to.lat == null ||
          to.lng == null ||
          from.label.trim().isEmpty ||
          to.label.trim().isEmpty) {
        await _handleDestinationTap();
        return;
      }
      await _runRouteFlow(
        () => _openCategoriesFromPicker(
          pickup: from.label,
          destination: to.label,
          pickupPosition: LatLng(from.lat!, from.lng!),
          pickupIsFallback: false,
          destinationPosition: LatLng(to.lat!, to.lng!),
          stops: const <String>[],
          stopPoints: const <GeoPoint?>[],
          scheduledAt: null,
          scheduled: false,
        ),
      );
    }());
  }

  /// Long-press on Home / Work / a custom place: change its address.
  Future<void> _editSavedPlace(String target, {String? customType}) =>
      _showAddressPicker(target: target, customType: customType);

  /// rider-41: a custom place is edited by its id; another place of the
  /// same kind is left alone.
  Future<void> _editCustomPlace(_SavedPlaceData place) => _showAddressPicker(
    target: 'custom',
    customType: place.type,
    placeId: place.id,
  );

  /// Saved-places design (owner 2026-11-18) steps 1-3: the places pop-up
  /// from the capsule's pin. A saved place or a recent address goes
  /// straight to the categories (pickup = where the rider is); a saved
  /// place's fixed category skips them (step 5); a recent address gets the
  /// S3 save sheet. The bar opens the usual Where to / Senare flows.
  Future<void> _openPlaces() async {
    final saved = popupPlaces(
      home: _placeOrNull(_homeAddress),
      work: _placeOrNull(_workAddress),
      others: [
        for (final p in _savedPlaces)
          (title: p.title, type: p.type, address: p.address),
      ],
    );
    final savedAddresses = {
      for (final p in saved) p.address.trim().toLowerCase(),
    };
    final choice = await PlacesPopup.open(
      context,
      places: saved,
      recent: [
        for (final a in _recentAddresses)
          if (!savedAddresses.contains(a.trim().toLowerCase())) a,
      ],
      onMenuTap: _openMenu,
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case PickSavedPlace(:final place):
        final kind = place.kind == 'custom' ? 'other' : place.kind;
        final fixed = await PlaceQuickSave().categoryFor(kind, place.address);
        if (!mounted) return;
        await _useSavedPlaceAsDestination(
          place.address,
          target: place.kind,
          customType: place.type,
          preferredCategoryId: fixed,
        );
      case PickRecent(:final address):
        await _useSavedPlaceAsDestination(
          address,
          target: 'destination',
          offerSave: true,
        );
      case PickAddPlace():
        await _openAddPlacePicker();
      case PickWhereTo():
        await _handleDestinationTap();
      case PickLater():
        await _openSchedule();
    }
  }

  /// HOME-RECENT (owner 2026-12-12): a Recent row passes [knownPoint] when
  /// the place has one (no lookup at all) and [alreadyNormalised] (a
  /// Recent was stored after normalising: one lookup at most).
  Future<void> _useSavedPlaceAsDestination(
    String? savedAddress, {
    required String target,
    String? customType,
    String? preferredCategoryId,
    bool offerSave = false,
    GeoPoint? knownPoint,
    bool alreadyNormalised = false,
  }) => _runRouteFlow(() async {
    final address = _placeOrNull(savedAddress) ?? '';
    if (address.isEmpty) {
      await _showAddressPicker(target: target, customType: customType);
      return;
    }
    // Fable item 10: the place's reads (pickup, the place, an airport and
    // its points) can take seconds on a slow server: a loader shows over
    // Home meanwhile, gone before the next screen opens.
    final hideLoader = _showPlaceReadsLoader();
    try {
      await _savedPlaceFlow(
        address,
        hideLoader: hideLoader,
        preferredCategoryId: preferredCategoryId,
        offerSave: offerSave,
        knownPoint: knownPoint,
        alreadyNormalised: alreadyNormalised,
      );
    } finally {
      hideLoader();
    }
  });

  Future<void> _savedPlaceFlow(
    String address, {
    required VoidCallback hideLoader,
    String? preferredCategoryId,
    required bool offerSave,
    GeoPoint? knownPoint,
    required bool alreadyNormalised,
  }) async {
    final destination = alreadyNormalised
        ? address
        : await _normaliseAddress(address);
    if (destination.isEmpty || !mounted) return;

    // ignore: invalid_use_of_protected_member
    setState(() {
      _destinationAddress = destination;
      // rider-u121: a saved place is a new route; stops left by an earlier
      // Where to flow the rider backed out of are not carried into it.
      _routeStops = const <String>[];
      _rememberAddress(destination);
    });
    await _persistAddressData();
    // Job 7 idea 2: the "+" on the categories screen reopens Plan your ride
    // with this route and a new empty stop.
    Route<dynamic>? categoriesRoute;
    Future<void>? addStopFlow;
    await _withParkedHomeMap(() async {
      final pickupResult = await _prefillPickup(
        _pickupAddress ?? 'Current location',
        null,
      );
      if (pickupResult == null || !mounted) return null;
      final pickupPosition = pickupResult.position;
      final bookingAddress = pickupResult.isFallback
          ? pickupResult.address
          : await _bookingPickup(pickupResult.address, pickupPosition);
      if (!mounted) return null;
      // ignore: invalid_use_of_protected_member
      setState(() {
        _pickupAddress = bookingAddress;
        _tripPickupLatLng = pickupResult.position;
      });
      if (!mounted) return null;
      final confirmedPickupPosition = pickupPosition;
      var resolvedDestination = destination;
      LatLng? destinationPosition;
      final known = knownPoint;
      if (known != null) {
        destinationPosition = LatLng(known.latitude, known.longitude);
      } else {
        switch (await _locationCtl.resolvePlace(destination)) {
          case GeocodeFound(:final value):
            resolvedDestination = value.address;
            destinationPosition = value.point;
          case GeocodeStale():
            // RIDE-18: a newer flow owns the geocode; stop without an error.
            return null;
          case GeocodeNotFound():
            if (mounted) {
              MoveraToast.show(
                context,
                context.l10n.homeChooseValidDestination,
              );
            }
            return null;
          case GeocodeFailed():
            // rider-45: offline or the lookup failed; say so, never abort
            // silently.
            if (mounted) {
              MoveraToast.show(context, context.l10n.routeCouldNotReach);
            }
            return null;
        }
      }
      // Bug 1, phone (2026-12-15): a Recent or saved place at an enabled
      // airport asks for the terminal first, as on Plan your ride; closing
      // the airport screen books nothing.
      final terminal = await _airportTerminalFor(
        resolvedDestination,
        destinationPosition,
        beforeScreen: hideLoader,
      );
      if (!mounted || terminal == false) return null;
      if (terminal case (final String label, final LatLng at)) {
        resolvedDestination = label;
        destinationPosition = at;
      }
      final confirmedDestinationPosition = destinationPosition;
      if (!mounted) return null;
      void askAddStop() {
        // ignore: invalid_use_of_protected_member
        setState(() {
          _destinationAddress = resolvedDestination;
          _destinationFix = (
            address: resolvedDestination,
            point: GeoPoint(
              confirmedDestinationPosition.latitude,
              confirmedDestinationPosition.longitude,
            ),
          );
        });
        // Fable (cause 6): Plan your ride opens over the categories, which
        // stay under it: closed with no change, they show again (no Home
        // in between).
        addStopFlow = _showRouteAddressPicker(
          initialField: 'destination',
          pickupPoint: pickupResult.isFallback
              ? null
              : GeoPoint(
                  confirmedPickupPosition.latitude,
                  confirmedPickupPosition.longitude,
                ),
          openWithNewStop: true,
          onClosedUnchanged: () async {},
          over: categoriesRoute,
        );
      }

      hideLoader();
      return pushCategories(
        context,
        SelectRide(
          pickupAddress: bookingAddress,
          destinationAddress: resolvedDestination,
          pickupPosition: confirmedPickupPosition,
          pickupIsFallback: pickupResult.isFallback,
          destinationPosition: confirmedDestinationPosition,
          stops: const <String>[],
          bookingMode: BookingMode.now,
          preferredCategoryId: preferredCategoryId,
          offerSaveAddress: offerSave ? resolvedDestination : null,
          onAddStop: _HomeState._stopsSupported ? askAddStop : null,
          onScheduled: (context, id) {
            _scheduledInFlow = true;
            return RideScheduledPage.open(
              context,
              reservationId: id,
              replace: true,
            );
          },
        ),
        settings: const RouteSettings(name: AppRoutes.selectRide),
        waitForClose: true,
        onRoute: (route) => categoriesRoute = route,
      );
    });
    await addStopFlow;
  }

  /// Fable item 10: a small loader over Home (after 150 ms, so a quick
  /// answer shows none); taps wait. Returns what takes it away (at once,
  /// any number of times).
  VoidCallback _showPlaceReadsLoader() {
    OverlayEntry? entry;
    var done = false;
    final timer = Timer(const Duration(milliseconds: 150), () {
      if (done || !mounted) return;
      final shown = OverlayEntry(builder: (_) => const _PlaceReadsLoader());
      entry = shown;
      Overlay.of(context, rootOverlay: true).insert(shown);
    });
    return () {
      if (done) return;
      done = true;
      timer.cancel();
      entry?.remove();
      entry?.dispose();
      entry = null;
    };
  }

  Future<T?> _withParkedHomeMap<T>(Future<T?> Function() action) async {
    final parkedNow = _mapParkingGuard.enter();
    final rideBefore = AppScope.instance.ride.rideId;
    final statusBefore = AppScope.instance.ride.status;
    try {
      if (parkedNow) {
        final parkingWatch = Stopwatch()..start();
        _parkHomeMap();
        // Let Flutter remove the platform map for one rendered frame before
        // the next map-heavy ride screen mounts.
        await WidgetsBinding.instance.endOfFrame;
        parkingWatch.stop();
        RouteTransitionMetrics.homeMapParking(parkingWatch.elapsed);
        if (!mounted) return null;
      }
      return await action();
    } finally {
      final resumeNow = _mapParkingGuard.exit();
      if (resumeNow && mounted) {
        // U6: a finished (or abandoned) booking flow must not leave its
        // pickup behind as the next booking's starting point.
        _tripPickupLatLng = null;
        // A ride that ended or was cancelled in this flow starts the next
        // booking from "Where to?", not from the last trip's destination.
        final ride = AppScope.instance.ride;
        final changed =
            ride.rideId != rideBefore || ride.status != statusBefore;
        if (_scheduledInFlow ||
            (changed &&
                (ride.status.isTerminal || ride.status.isCompletedSurface))) {
          _destinationAddress = null;
          _routeStops = const <String>[];
        }
        _scheduledInFlow = false;
        _closeDestinationSheet();
        // NAV-3: the flow's page can be replaced by another one (Book for
        // later -> Ride scheduled). Stay parked until Home is on top again.
        // A route flow that goes on (Back on the categories screen reopens
        // Plan your ride) gets the grace of [_syncRouteParking] instead of
        // a map for the frame in between.
        if (_homeIsCurrent) {
          if (_routeFlowOpen) {
            _syncRouteParking();
          } else {
            _resumeHomeMap();
          }
        }
      }
    }
  }

  void _resetPickupLabel() {
    final here = _gpsPickup;
    final generation = ++_pickupLabelGeneration;
    _pickupLabelAt = here;
    // ignore: invalid_use_of_protected_member
    setState(() {
      // U6: the label and the point go together; neither outlives the flow.
      _tripPickupLatLng = null;
      _pickupAddress = here == null
          ? locationOffPickupLabel
          : 'Current location';
    });
    if (here == null) return;
    // N7: a coarse fix names no street; the next good fix relabels.
    if (!HomeLocationController.nameable(_locationCtl.lastFixAccuracyMeters)) {
      return;
    }
    _pickupLabelAskedAt = DateTime.now();
    unawaited(() async {
      String? address;
      try {
        address = await AppScope.instance.geocoding.reverse(
          GeoPoint(here.latitude, here.longitude),
        );
      } catch (_) {
        return;
      }
      final clean = address?.trim() ?? '';
      if (!mounted ||
          generation != _pickupLabelGeneration ||
          clean.isEmpty ||
          isRawCoordinateLabel(clean) ||
          _routeFlowOpen ||
          _mapParkingGuard.isParked ||
          !isPlaceholderPickupLabel(_pickupAddress)) {
        return;
      }
      // ignore: invalid_use_of_protected_member
      setState(() => _pickupAddress = clean);
    }());
  }

  Future<PickupMapResult?> _openPickupMapPicker(
    String address, {
    bool isDestination = false,
  }) async {
    var cleanAddress = address.trim();
    // U6: only text the rider actually typed is forward-geocoded. The stored
    // pickup label came from GPS, a dropped pin or an earlier booking, and a
    // raw coordinate string is not a place — geocoding either one moved the
    // picker to wherever the *previous* trip's address resolved to.
    final storedLabel = _pickupAddress?.trim() ?? '';
    final typedByRider =
        !isPlaceholderPickupLabel(cleanAddress) &&
        !isUnusablePickupLabel(cleanAddress) &&
        cleanAddress != storedLabel;
    // This booking's own confirmed pickup (cleared when the flow ends).
    LatLng? chosen = _tripPickupLatLng;
    if (typedByRider || isDestination) {
      final geocoded = await _locationCtl.geocodeLatLng(cleanAddress);
      if (geocoded != null) chosen = geocoded;
    }
    final gps = _gpsPickup;
    // rider-u114: an approximate fix still opens the picker near the rider,
    // as a fallback point the rider has to move.
    final initialPosition =
        chosen ?? gps ?? _currentLatLng ?? _HomeState._initialPosition.target;
    // D-002: with no fix and no chosen pickup the picker opens on a default
    // map point; it must not be confirmable as if it were the rider's spot.
    final positionIsFallback = chosen == null && gps == null;
    if (chosen == null) {
      cleanAddress = gps != null ? 'Current location' : locationOffPickupLabel;
    }
    if (!mounted) return null;
    return _withParkedHomeMap(() async {
      final result = await ConfirmPickupSpot.open(
        context,
        initialPosition: initialPosition,
        initialAddress: cleanAddress.isEmpty
            ? (_pickupAddress ?? 'Current location')
            : cleanAddress,
        title: isDestination
            ? context.l10n.confirmDestination
            : context.l10n.confirmPickupSpot,
        confirmLabel: isDestination
            ? context.l10n.confirmDestination
            : context.l10n.confirmPickup,
        positionIsFallback: positionIsFallback,
        // U6 / D-011: opened at GPS (or the fallback) — take a fresh fix.
        // rider-u114: never re-seeded from an approximate fix.
        refreshCurrentLocation:
            chosen == null && !_locationCtl.preciseLocationOff,
      );
      if (result == null) return null;
      return PickupMapResult(
        address: result.address,
        position: result.position,
      );
    });
  }

  /// The pickup the categories screen starts from: a point the rider chose,
  /// an address they typed, or else their current location. Only with no
  /// location at all does the map picker open here.
  Future<PickupMapResult?> _prefillPickup(
    String address,
    GeoPoint? point, {
    bool throwOnFailure = false,
  }) async {
    final clean = address.trim();
    if (point != null) {
      return PickupMapResult(
        address: clean,
        position: LatLng(point.latitude, point.longitude),
      );
    }
    final typedByRider =
        !isPlaceholderPickupLabel(clean) &&
        !isUnusablePickupLabel(clean) &&
        clean != (_pickupAddress?.trim() ?? '');
    if (typedByRider) {
      switch (await _locationCtl.resolveLatLng(clean)) {
        case GeocodeFound(:final value):
          return PickupMapResult(address: clean, position: value);
        case GeocodeStale():
          // RIDE-18: superseded — never swap the typed pickup for GPS.
          return null;
        case GeocodeFailed():
          // rider-45: the lookup failed; the typed pickup is not swapped for
          // GPS either.
          if (throwOnFailure) throw const RouteLookupFailed();
          if (mounted) {
            MoveraToast.show(context, context.l10n.routeCouldNotReach);
          }
          return null;
        case GeocodeNotFound():
          break;
      }
    }
    // No fix yet (Safari's permission prompt, a slow first fix): wait for it
    // rather than sending the rider to the old map picker.
    final here = await _awaitCurrentFix();
    if (!mounted) return null;
    if (here != null) {
      return PickupMapResult(
        address: typedByRider ? 'Current location' : clean,
        position: here,
      );
    }
    // Still nothing: the categories screen opens as usual and Set location
    // starts on a placeholder point the rider has to move (or allow
    // location) before it can be confirmed.
    return PickupMapResult(
      address: locationOffPickupLabel,
      position: _currentLatLng ?? _HomeState._initialPosition.target,
      isFallback: true,
    );
  }

  /// The step after the rider taps a real destination.
  ///
  /// Runs under the address screen, which stays open: a lookup the server
  /// could not answer (offline, a timeout, a 5xx while it wakes) is thrown
  /// as [RouteLookupFailed], so the screen says so with Try again instead
  /// of a toast under it that reads as a silent return to Home.
  Future<Map<String, dynamic>?> _confirmRouteSelection(
    RoutePickerSelection selection, {
    bool scheduled = false,
    DateTime? keepScheduledAt,
  }) async {
    // Book now always confirms pickup; GPS only prefills. The confirm step
    // is Set pickup, opened after Book on the categories screen.
    final pickup = await _prefillPickup(
      selection.pickup,
      selection.pickupPoint,
      throwOnFailure: true,
    );
    if (pickup == null || !mounted) return null;
    var destination = selection.destination;
    var destinationPoint = selection.destinationPoint;
    if (destinationPoint == null) {
      final outcome = await _locationCtl.resolvePlace(destination);
      final geocoded = outcome.valueOrNull;
      if (geocoded == null) {
        if (outcome is GeocodeFailed) throw const RouteLookupFailed();
        if (mounted && outcome is GeocodeNotFound) {
          MoveraToast.show(context, context.l10n.homeChooseValidDestination);
        }
        return null;
      }
      destination = geocoded.address;
      destinationPoint = GeoPoint(
        geocoded.point.latitude,
        geocoded.point.longitude,
      );
    }
    DateTime? scheduledAt;
    Route<dynamic>? scheduleRoute;
    if (scheduled) {
      if (!mounted) return null;
      // Q9: times are the pickup zone's local time, in the time zone its
      // config names; rider-r4-10: up to the zone's reservation horizon,
      // as on the schedule screen.
      final window = await AppScope.instance.riderConfig.bookingWindowAt(
        pickup.position.latitude,
        pickup.position.longitude,
      );
      if (!mounted) return null;
      // Owner A (v0.18.19): Book later is off in this zone: say so, book
      // nothing (the button stays on screen).
      if (!window.reservationsOn) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.l10n.resErrZoneOff)));
        return null;
      }
      // Job 7 idea 2: back from "+" on the categories screen, the time the
      // rider already chose stays.
      // Fable review: a kept time that is now too soon is not skipped
      // past the check: the time screen opens on it, which moves it to the
      // next legal slot and says so.
      final kept = keepScheduledAt;
      final schedule = PickupSchedule(
        window.timeZone,
        horizonDays: window.horizonDays,
      );
      if (kept != null && schedule.isLegalPickup(kept)) {
        scheduledAt = kept;
      } else {
        // Matrix 2026-12-15: the time screen stays until the categories
        // cover it (no Plan your ride flashing in between); Home removes it.
        // Review round 3: no client trip-time guess before a quote.
        final picked = await ScheduleDateTimeSelector.chooseKeepingOpen(
          context,
          initial: kept,
          timeZone: window.timeZone,
          horizonDays: window.horizonDays,
          freeChangeBeforeMin: window.freeChangeBeforeMin,
        );
        scheduledAt = picked?.at;
        scheduleRoute = picked?.route;
      }
      // Backing out of the time picker returns to Where to.
      if (scheduledAt == null || !mounted) return null;
    }
    return {
      'pickup': pickup.address,
      'pickupLat': pickup.position.latitude,
      'pickupLng': pickup.position.longitude,
      'pickupIsFallback': pickup.isFallback,
      'destination': destination,
      'destinationLat': destinationPoint.latitude,
      'destinationLng': destinationPoint.longitude,
      'scheduleRoute': ?scheduleRoute,
      'stops': selection.stops,
      // rider-r5-36: the points the rider picked, so no stop is located
      // again from its label.
      'stopPoints': [
        for (var i = 0; i < selection.stops.length; i++)
          i < selection.stopPoints.length ? selection.stopPoints[i] : null,
      ],
      if (scheduledAt != null) 'scheduledAt': scheduledAt.toIso8601String(),
    };
  }

  Future<void> _showRouteAddressPicker({
    required String initialField,
    EarlyInputCapture? capture,
    bool scheduled = false,
    String? initialRideId,
    GeoPoint? pickupPoint,
    bool fromBar = false,
    bool openWithNewStop = false,
    DateTime? keepScheduledAt,
    Future<void> Function()? onClosedUnchanged,
    Route<dynamic>? replacing,
    Route<dynamic>? over,
  }) async {
    // Either the capture the caller started at tap time, or a fresh one for
    // entry points that open the picker directly.
    final routeCapture = capture ?? (EarlyInputCapture()..start());
    final ownsCapture = capture == null;
    final gps = _gpsPickup;
    // Owner round 1: reopened from the categories screen, the picker starts
    // from the pickup the rider had confirmed, not from GPS.
    final here =
        pickupPoint ??
        (gps == null ? null : GeoPoint(gps.latitude, gps.longitude));
    Map<String, dynamic>? draft;
    // Matrix 2026-12-15: Plan your ride stays (busy) under the categories,
    // so neither the way in nor Back shows Home in between; it leaves
    // unseen when the flow ends another way.
    final ready = Completer<Map<String, dynamic>?>();
    PageRoute<Map<String, dynamic>>? pickerRoute;
    Route<dynamic>? timeRoute;
    // Fable (D): covered by the categories, Plan your ride is idle again.
    final covered = ValueNotifier<int>(0);
    void dropTimeScreen() {
      final r = timeRoute;
      timeRoute = null;
      if (r == null || !r.isActive || !mounted) return;
      if (r.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(r);
      }
    }

    void closePicker() {
      dropTimeScreen();
      final open = pickerRoute;
      pickerRoute = null;
      if (open == null || !open.isActive || !mounted) return;
      if (identical(_flowRoute, open)) _flowRoute = null;
      if (open.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(open);
      }
    }

    try {
      final page = RoutePickerPage(
        pickupAddress: _placeOrNull(_pickupAddress),
        pickupUpdates: pickupPoint == null ? _livePickup : null,
        destinationAddress: _destinationAddress ?? '',
        destinationPoint: _routeDestinationPoint,
        stops: _HomeState._stopsSupported ? _routeStops : const <String>[],
        stopPoints: _HomeState._stopsSupported ? _routeStopPoints : const [],
        stopsSupported: _HomeState._stopsSupported,
        initialField: initialField,
        openWithNewStop: openWithNewStop && _HomeState._stopsSupported,
        capture: routeCapture,
        here: here,
        homeAddress: _placeOrNull(_homeAddress),
        workAddress: _placeOrNull(_workAddress),
        savedPlaces: _places.savedPlaces,
        recent: _recentAddresses,
        recentPoints: _places.recentPoints,
        onSetFavourite: (target) async {
          await _showAddressPicker(target: target);
          return _placeOrNull(target == 'home' ? _homeAddress : _workAddress);
        },
        // Guest booking R2: "For me" in the new booking (now and later).
        // Fable G1 (b): the same answer gates guestName at send time.
        guestBooking: AppScope.instance.riderConfig
            .current()
            .then(guestBookingOn, onError: (Object _) => false)
            .then((on) => GuestRiderDraft.instance.featureOn = on),
        onPickOnMap: ({required pickup, required address}) async {
          final result = await _openPickupMapPicker(
            address,
            isDestination: !pickup,
          );
          if (result == null) return null;
          return RoutePickerMapPick(
            address: result.address,
            point: GeoPoint(
              result.position.latitude,
              result.position.longitude,
            ),
          );
        },
        onFinish: (selection) => _confirmRouteSelection(
          selection,
          scheduled: scheduled,
          keepScheduledAt: keepScheduledAt,
        ),
        onReady: (finished) {
          if (!ready.isCompleted) ready.complete(finished);
        },
        idleWhen: covered,
      );
      final PageRoute<Map<String, dynamic>> route = replacing != null
          // Back from the categories: the same route is already on screen
          // (the old Plan your ride under them); this one takes its place
          // at once, then the old one leaves from under it.
          ? PageRouteBuilder<Map<String, dynamic>>(
              pageBuilder: (_, __, ___) => page,
              transitionDuration: Duration.zero,
              reverseTransitionDuration: whereToSplitDuration,
              transitionsBuilder: (_, animation, __, child) =>
                  FadeTransition(opacity: animation, child: child),
            )
          : fromBar
          ? WhereToSlideTransition(
              page,
              startFraction: _barTopFraction(),
              barInset: _barInset(),
            )
          : BottomToTopTransition(page);
      // STEP 1: Home measures nothing until this route has fully left.
      _flowRoute = route;
      pickerRoute = route;
      unawaited(
        Navigator.of(context).push<Map<String, dynamic>>(route).then((v) {
          if (!ready.isCompleted) ready.complete(v);
        }),
      );
      final old = replacing;
      if (old != null && old.isActive) Navigator.of(context).removeRoute(old);
      draft = await ready.future;
      timeRoute = draft?['scheduleRoute'] as Route<dynamic>?;
    } finally {
      if (ownsCapture) routeCapture.stop();
    }

    // Fable (B): whatever goes wrong after the pick, the busy Plan your
    // ride never stays on screen.
    try {
      await debugRouteFlowFault?.call();
      if (!mounted) return;
      if (draft == null) {
        // Fable review item 1: opened by "+" and closed with no change: back
        // to Choose your ride with the route it had.
        if (onClosedUnchanged != null && _homeIsCurrent) {
          await onClosedUnchanged();
        } else if (onClosedUnchanged == null) {
          // Guest booking R7: the booking was left, so is its guest.
          GuestRiderDraft.instance.clear();
        }
        return;
      }
      final rawPickup = draft['pickup'] as String? ?? '';
      final rawDestination = draft['destination'] as String? ?? '';
      final rawStops = (draft['stops'] as List<dynamic>? ?? <dynamic>[])
          .whereType<String>()
          .toList();
      final rawStopPoints = (draft['stopPoints'] as List<dynamic>? ?? const [])
          .map((point) => point is GeoPoint ? point : null)
          .toList();
      final routePreparationWatch = Stopwatch()..start();
      final normaliseBatch = _locationCtl.beginNormalisationBatch();
      final normalizedRoute = await Future.wait<String>([
        _normaliseAddress(rawPickup, generation: normaliseBatch),
        _normaliseAddress(rawDestination, generation: normaliseBatch),
        ...rawStops.map(
          (stop) => _normaliseAddress(stop, generation: normaliseBatch),
        ),
      ]);
      routePreparationWatch.stop();
      RouteTransitionMetrics.routePreparation(
        routePreparationWatch.elapsed,
        stopCount: rawStops.length,
      );
      var pickup = normalizedRoute[0];
      final destination = normalizedRoute[1];
      final stops = <String>[];
      final stopPoints = <GeoPoint?>[];
      final normalizedStops = normalizedRoute.skip(2).toList();
      for (var i = 0; i < normalizedStops.length; i++) {
        if (normalizedStops[i].isEmpty) continue;
        stops.add(normalizedStops[i]);
        stopPoints.add(i < rawStopPoints.length ? rawStopPoints[i] : null);
      }
      if (!mounted) return;
      final pickupLat = draft['pickupLat'] as double?;
      final pickupLng = draft['pickupLng'] as double?;
      final pickupIsFallback = draft['pickupIsFallback'] == true;
      final exactPickupPosition = pickupLat != null && pickupLng != null
          ? LatLng(pickupLat, pickupLng)
          : (_tripPickupLatLng ?? _gpsPickup);
      if (exactPickupPosition != null) {
        pickup = await _bookingPickup(pickup, exactPickupPosition);
        if (!mounted) return;
      }
      final destinationLat = draft['destinationLat'] as double?;
      final destinationLng = draft['destinationLng'] as double?;
      final exactDestinationPosition =
          destinationLat != null && destinationLng != null
          ? LatLng(destinationLat, destinationLng)
          : null;
      // ignore: invalid_use_of_protected_member
      setState(() {
        if (pickup.isNotEmpty) _pickupAddress = pickup;
        if (exactPickupPosition != null) {
          _tripPickupLatLng = exactPickupPosition;
        }
        _destinationAddress = destination.isEmpty
            ? _destinationAddress
            : destination;
        _routeStops = stops;
        _stopFixes = (stops: List.of(stops), points: List.of(stopPoints));
        if (destination.isNotEmpty && exactDestinationPosition != null) {
          _destinationFix = (
            address: destination,
            point: GeoPoint(
              exactDestinationPosition.latitude,
              exactDestinationPosition.longitude,
            ),
          );
        }
        if (pickup.isNotEmpty) {
          _rememberAddress(pickup, position: exactPickupPosition);
        }
        if (destination.isNotEmpty) {
          _rememberAddress(destination, position: exactDestinationPosition);
        }
        for (final (i, stop) in stops.indexed) {
          final point = stopPoints[i];
          _rememberAddress(
            stop,
            position: point == null
                ? null
                : LatLng(point.latitude, point.longitude),
          );
        }
      });
      await _persistAddressData();
      if (destination.isNotEmpty) {
        final pickupPosition = exactPickupPosition;
        final destinationPosition = exactDestinationPosition;
        if (pickupPosition == null || destinationPosition == null || !mounted) {
          if (mounted) {
            closePicker();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.l10n.homeChooseValidRoute)),
            );
          }
          return;
        }
        final scheduledAt = DateTime.tryParse(
          draft['scheduledAt'] as String? ?? '',
        );
        await _openCategoriesFromPicker(
          pickup: pickup.isNotEmpty
              ? pickup
              : (_pickupAddress ?? 'Current location'),
          destination: destination,
          pickupPosition: pickupPosition,
          pickupIsFallback: pickupIsFallback,
          destinationPosition: destinationPosition,
          stops: stops,
          stopPoints: stopPoints,
          scheduledAt: scheduledAt,
          scheduled: scheduled,
          initialRideId: initialRideId,
          // Plan your ride stays under the categories (Back shows it); the
          // time screen leaves once they cover it.
          under: pickerRoute,
          coveredBy: () {
            dropTimeScreen();
            covered.value++;
            // Opened by "+" over the categories: the old ones leave, unseen,
            // once the new ones cover this screen.
            final old = over;
            if (old != null && old.isActive && !old.isCurrent && mounted) {
              Navigator.of(context).removeRoute(old);
            }
          },
        );
      }
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'route flow',
        ),
      );
    } finally {
      closePicker();
    }
  }

  /// The categories screen for a route from Plan your ride; a plain Back
  /// reopens Plan your ride, "+" reopens it on a new empty stop.
  Future<void> _openCategoriesFromPicker({
    required String pickup,
    required String destination,
    required LatLng pickupPosition,
    required bool pickupIsFallback,
    required LatLng destinationPosition,
    required List<String> stops,
    required List<GeoPoint?> stopPoints,
    required DateTime? scheduledAt,
    required bool scheduled,
    String? initialRideId,
    String? preferredCategoryId,
    String? offerSaveAddress,
    ModalRoute<Object?>? under,
    VoidCallback? coveredBy,
  }) async {
    // Owner round 1: what tells a plain Back on the categories screen from
    // a booking or a schedule, which leave it another way.
    final rideBefore = AppScope.instance.ride.rideId;
    final statusBefore = AppScope.instance.ride.status;
    var scheduledHere = false;
    // Job 7 idea 2: the "+" in the categories bar opens Plan your ride
    // over the categories (Fable, cause 6: no Home in between).
    Route<dynamic>? categoriesRoute;
    Future<void>? addStopFlow;
    var addStopOpen = false;
    // Saved-places design step 7 (owner 2026-11-18): a saved place picked
    // here, now or Senare, opens with its fixed category like the pop-up.
    var fixedCategory = preferredCategoryId;
    if (fixedCategory == null && initialRideId == null && stops.isEmpty) {
      fixedCategory = await PlaceQuickSave().categoryForAddress(destination);
    }
    if (!mounted) return;
    // Plan your ride under the categories is only for Back: once a ride is
    // booked or scheduled it leaves at once, unseen (else the end of the
    // ride, which pops back to Home, would slide it away over Home).
    void leaveUnder() {
      final r = under;
      if (r == null || !r.isActive || r.isCurrent || !mounted) return;
      if (identical(_flowRoute, r)) _flowRoute = null;
      Navigator.of(context).removeRoute(r);
    }

    final rideStatus = AppScope.instance.ride.statusListenable;
    void onRide() {
      // A booking (bookingRequested and on), not the categories' own
      // quote states (quoteLoading, rideOptionsReady...).
      final status = AppScope.instance.ride.status;
      if (status != statusBefore &&
          status.index >= RideStatus.bookingRequested.index) {
        leaveUnder();
      }
    }

    if (under != null) rideStatus.addListener(onRide);
    // Park the Home map before opening categories. Two Google Maps at once
    // crashes the browser tab on Flutter web.
    final result = await _withParkedHomeMap(() {
      return pushCategories<Object?>(
        context,
        SelectRide(
          pickupAddress: pickup,
          destinationAddress: destination,
          pickupPosition: pickupPosition,
          pickupIsFallback: pickupIsFallback,
          destinationPosition: destinationPosition,
          stops: List<String>.from(stops),
          stopPoints: List<GeoPoint?>.from(stopPoints),
          bookingMode: scheduledAt == null
              ? BookingMode.now
              : BookingMode.scheduled,
          lockBookingMode: scheduledAt != null,
          initialScheduledFor: scheduledAt,
          // NAV-11: a Home card asked for this category.
          initialRideId: initialRideId,
          preferredCategoryId: fixedCategory,
          offerSaveAddress: offerSaveAddress,
          onAddStop: _HomeState._stopsSupported
              ? () {
                  addStopOpen = true;
                  addStopFlow = _showRouteAddressPicker(
                    initialField: 'destination',
                    scheduled: scheduled,
                    initialRideId: initialRideId,
                    pickupPoint: pickupIsFallback
                        ? null
                        : GeoPoint(
                            pickupPosition.latitude,
                            pickupPosition.longitude,
                          ),
                    openWithNewStop: true,
                    keepScheduledAt: scheduledAt,
                    onClosedUnchanged: () async {},
                    over: categoriesRoute,
                  ).whenComplete(() => addStopOpen = false);
                }
              : null,
          onScheduled: (context, id) {
            scheduledHere = true;
            leaveUnder();
            _scheduledInFlow = true;
            return RideScheduledPage.open(
              context,
              reservationId: id,
              replace: scheduledAt == null,
              untilHome: scheduledAt != null,
            );
          },
        ),
        settings: const RouteSettings(name: AppRoutes.selectRide),
        // Back reopens the address screen after the reverse played out.
        waitForClose: true,
        onShown: coveredBy,
        onRoute: (route) => categoriesRoute = route,
      );
    });
    coveredBy?.call();
    if (under != null) rideStatus.removeListener(onRide);
    // Plan your ride under the categories is on top again after a Back.
    final pickerUnder = under != null && under.isActive;
    void dropUnder() {
      if (!pickerUnder || !under.isActive || !mounted) return;
      if (identical(_flowRoute, under)) _flowRoute = null;
      if (under.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(under);
      }
    }

    // Replaced by the categories of the route "+" changed: Plan your ride
    // under them leaves too, and that flow goes on.
    final handedOver = addStopFlow;
    if (handedOver != null && addStopOpen) {
      dropUnder();
      await handedOver;
      return;
    }

    // Owner round 1: Back (the arrow or the system back) on the
    // categories screen returns to the address screen, filled with the
    // same route, instead of Home. Only for a plain Back: Home on top
    // again, no result, nothing booked or scheduled. Each reopen waits
    // for the rider, so this cannot loop.
    final ride = AppScope.instance.ride;
    final backedOut =
        mounted &&
        result == null &&
        !scheduledHere &&
        (_homeIsCurrent || (pickerUnder && under.isCurrent)) &&
        ride.rideId == rideBefore &&
        ride.status == statusBefore;
    if (!backedOut) {
      dropUnder();
      return;
    }
    await _showRouteAddressPicker(
      initialField: 'destination',
      scheduled: scheduled,
      initialRideId: initialRideId,
      pickupPoint: pickupIsFallback
          ? null
          : GeoPoint(pickupPosition.latitude, pickupPosition.longitude),
      // The old Plan your ride (on screen again) gives way at once.
      replacing: pickerUnder && under.isActive ? under : null,
    );
  }

  Future<void> _openAddPlacePicker() async {
    if (_savedPlaces.length >= _HomeState._maxCustomPlaces) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.homeMaxCustomPlaces)));
      return;
    }
    const placeTypes = <String>[
      'gym',
      'mall',
      'school',
      'airport',
      'family',
      'restaurant',
      'other',
    ];
    final type = await MoveraSheet.show<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.24),
      builder: (sheetContext) {
        return PointerInterceptor(
          child: Container(
            padding: EdgeInsets.fromLTRB(
              ResSize.w * 18,
              ResSize.h * 12,
              ResSize.w * 18,
              ResSize.h * 24,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(30),
                topRight: Radius.circular(30),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: ResSize.w * 42,
                  height: ResSize.h * 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCED4D8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                18.height,
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextWidget(
                    text: context.l10n.homeWhatPlaceToSave,
                    color: _HomeState._premiumInk,
                    fontSize: 17,
                    fontWeight: fwBold,
                  ),
                ),
                16.height,
                Wrap(
                  spacing: ResSize.w * 9,
                  runSpacing: ResSize.h * 9,
                  children: placeTypes.map((placeType) {
                    return Material(
                      color: const Color(0xFFF5F7F7),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        onTap: () => Navigator.pop(sheetContext, placeType),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: ResSize.w * 13,
                            vertical: ResSize.h * 11,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _placeIcon(placeType),
                                size: ResSize.h * 18,
                                color: _HomeState._premiumAccent,
                              ),
                              7.width,
                              TextWidget(
                                text: _placeLabel(placeType),
                                color: _HomeState._premiumInk,
                                fontSize: 11,
                                fontWeight: fwSemiBold,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (type == null || !mounted) return;
    await _showAddressPicker(target: 'custom', customType: type);
  }
}

/// Tests only: runs after Plan your ride answers, before the route is
/// prepared; a throw stands for any unexpected failure there.
@visibleForTesting
Future<void> Function()? debugRouteFlowFault;

/// Fable item 10: the loader over Home while a place's reads run.
class _PlaceReadsLoader extends StatelessWidget {
  const _PlaceReadsLoader();

  @override
  Widget build(BuildContext context) => const Positioned.fill(
    child: AbsorbPointer(
      child: ColoredBox(
        color: Color(0x33FFFFFF),
        child: Center(
          child: Material(
            key: ValueKey('home-place-loader'),
            color: Colors.white,
            elevation: 6,
            shape: CircleBorder(),
            child: Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Color(0xFF2D5878),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
