part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

/// Owner 2026-11-23 (approved search screen): the rider's own marker, the
/// share-location sheet, the locked pickup with "Justera" and its edit
/// mode, and the round quick actions of the pulled-up sheet.
extension _FindingDriversSearchExtras on _FindingDriversState {
  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Future<void> _prepareSearchMarks() async {
    final label = L10n.current.fdAdjustPill;
    final adjust = await AdjustPillMarker.createIcon(label);
    // The pins at rest first, so they are on the map at once; the pictures
    // of the movement follow.
    final still = {
      for (final known in const [true, false])
        known: await SearchingRiderMarker.pins(known: known, steps: 1),
    };
    if (!mounted) return;
    _riderPins = still;
    _adjustIcon = adjust;
    _loadMapBits();
    setState(() {});
    if (_reduceMotion) return;
    final pins = <bool, List<BitmapDescriptor>>{};
    final waves = <bool, List<BitmapDescriptor>>{};
    for (final known in const [true, false]) {
      pins[known] = await SearchingRiderMarker.pins(known: known);
      waves[known] = await SearchingRiderMarker.waves(known: known);
    }
    if (!mounted) return;
    _riderPins = pins;
    _riderWaves = waves;
    _syncPulse();
    _loadMapBits();
    setState(() {});
  }

  Future<void> _readRiderFix() async {
    final fix = await _riderLocation.current();
    if (!mounted) return;
    _setRiderFix(fix);
  }

  void _setRiderFix(GeoPoint? fix) {
    _riderFix = fix;
    _syncPulse();
    _loadMapBits();
    setState(() {});
  }

  /// Job 16: the ring blinks and the wave goes out, blue and grey (never
  /// with reduce motion: then the pin stands still, without a wave).
  void _syncPulse() {
    if (_reduceMotion || _riderWaves.isEmpty) {
      _pulseTimer?.cancel();
      _pulseTimer = null;
      _pulseStep = 0;
      return;
    }
    _pulseTimer ??= Timer.periodic(SearchingRiderMarker.tick, (_) {
      // Nobody sees it, or the finger is on the sheet: the map rests.
      final app = WidgetsBinding.instance.lifecycleState;
      final away = app != null && app != AppLifecycleState.resumed;
      // Nor does it get new pictures while the pickup is changed.
      if (!mounted || away || _mapParked || _sheetMoving || _editingPickup) {
        return;
      }
      _pulseStep++;
      // Only the rider's own marks change, never the whole map or screen.
      _markers = {
        for (final marker in _markers)
          if (!_riderMarkIds.contains(marker.markerId)) marker,
        ..._riderMarkers(),
      };
      _mapBits.value++;
    });
  }

  static final _riderMarkIds = {
    const MarkerId('rider-known'),
    const MarkerId('rider-unknown'),
    const MarkerId('rider-wave'),
  };

  /// The rider's pin and the wave under it: blue at the fix; grey beside
  /// the pickup when the location is not shared.
  Set<Marker> _riderMarkers() {
    final fix = _riderFix;
    final known = fix != null;
    final pins = _riderPins[known];
    final waves = _riderWaves[known];
    if (pins == null) return const {};
    final last = known ? null : LocationRepository.sessionFix;
    final position = fix != null
        ? LatLng(fix.latitude, fix.longitude)
        : last != null
        ? LatLng(last.latitude, last.longitude)
        : _pickupPosition;
    // No position at all: drawn just below left of the pickup pin.
    final anchor = known || last != null
        ? SearchingRiderMarker.anchor
        : const Offset(1, 0);
    final onTap = known ? null : () => unawaited(_openShareLocation());
    return {
      if (waves != null && _pulseTimer != null)
        Marker(
          markerId: const MarkerId('rider-wave'),
          position: position,
          icon: waves[_pulseStep % waves.length],
          anchor: anchor,
          zIndexInt: 0,
          consumeTapEvents: !known,
          onTap: onTap,
        ),
      Marker(
        markerId: MarkerId(known ? 'rider-known' : 'rider-unknown'),
        position: position,
        icon: pins[_pulseStep % pins.length],
        anchor: anchor,
        zIndexInt: 1,
        consumeTapEvents: !known,
        onTap: onTap,
        infoWindow: known
            ? InfoWindow(title: L10n.current.fdYourLocation)
            : InfoWindow.noText,
      ),
    };
  }

  /// The "Adjust location" pill beside the locked pickup pin.
  Marker? _adjustMarker() {
    final icon = _adjustIcon;
    if (icon == null ||
        _editingPickup ||
        RiderModeration.noRideChanges ||
        _match.matchCount > 0) {
      return null;
    }
    return Marker(
      markerId: const MarkerId('pickup-adjust'),
      position: _pickupPosition,
      icon: icon,
      anchor: AdjustPillMarker.anchor,
      zIndexInt: 2,
      consumeTapEvents: true,
      onTap: _startPickupEdit,
    );
  }

  Future<void> _openShareLocation() async {
    if (_shareSheetOpen || _leaving || _editingPickup) return;
    _shareSheetOpen = true;
    // Where the zone shares places with drivers, and for an own ride, this is
    // the once-only question (owner 2026-12-24): its button counts for every
    // ride, and the ride page does not ask again.
    final always =
        (_zoneConfig?.liveLocation.share ?? false) &&
        GuestNames.instance.ownRideKnown(AppScope.instance.ride.rideId);
    final share = await askShareLocation(context, always: always);
    if (always && share != null) {
      await ShareLocationMemory.rememberAnswer(share);
    }
    _shareSheetOpen = false;
    if (share == true && mounted) {
      final fix = await _riderLocation.request();
      if (mounted && fix != null) _setRiderFix(fix);
    }
    if (mounted) _drainDeferredNavigation();
  }

  // ---- pickup edit mode ----

  /// The trip zone's `booking.maxPickupMoveMeters` (never hard-coded).
  int get _maxPickupMeters =>
      _zoneConfig?.maxPickupMoveMeters ??
      RiderAppConfig.defaultMaxPickupMoveAfterAcceptMeters;

  double get _editMeters => GeoDistance.metersBetween(
    _pickupPosition.latitude,
    _pickupPosition.longitude,
    _editTarget.latitude,
    _editTarget.longitude,
  );

  bool get _editBeyond => _editMeters > _maxPickupMeters;

  /// The room at the bottom for the edit card; the pin stands in the middle
  /// of the map above it.
  static const double _editCardRoom = 300;

  /// The pin's tip on the screen. The map box is the whole screen
  /// (it runs on under the card), so its own middle is lower.
  double _editPinY(double height) => (height - _editCardRoom) / 2;

  double get _editPinAboveCentre {
    final height = MediaQuery.sizeOf(context).height;
    return height / 2 - _editMapLift - _editPinY(height);
  }

  /// Point 18: the map box stands up a little while the pickup is changed,
  /// so that Google's logo can stand on the card with its price on a small
  /// phone or with large text. Always the same, whatever the card shows: the
  /// ground under the still pin never moves by it.
  double get _editMapLift {
    if (LogoOverSheet.web || !LogoOverSheet.enabled) return 0;
    final text = MediaQuery.textScalerOf(context).scale(1);
    final reach = MediaQuery.sizeOf(context).height / 2 - 24;
    return (340 * text - reach).clamp(0.0, 120 * text);
  }

  /// The camera that puts [point] under the pin's tip.
  LatLng _editCameraFor(LatLng point, double zoom) =>
      setPickupCameraFor(point, zoom, _editPinAboveCentre);

  /// Only while the pickup is changed, and only once the map has come: a
  /// limit during the opening move would make the map jump.
  double? get _editMinZoom => _editingPickup && _editOpened
      ? pickupEditMinZoom(
          radius: _maxPickupMeters.toDouble(),
          width: MediaQuery.sizeOf(context).width,
          latitude: _pickupPosition.latitude,
        )
      : null;

  /// A move still running (the search's own fit) stops first: a late step
  /// of it must never land after this one.
  Future<void> _sendEditCamera(CameraUpdate update) async {
    final controller = _mapController;
    if (controller == null) return;
    mapViewOf(controller).interrupt();
    try {
      await controller.animateCamera(update);
    } catch (_) {
      // The map is gone.
    }
  }

  /// How long the opening move takes at the most, where the map says
  /// nothing about its end.
  static const Duration _editOpening = Duration(milliseconds: 350);

  void _editIsOpen() {
    _editOpenTimer?.cancel();
    if (!mounted || !_editingPickup || _editOpened) return;
    setState(() => _editOpened = true);
  }

  /// Never a place in it.
  void _logEdit(String what) {
    AppLog.info('pickup_edit.$what');
    TraceLog.instance.action('pickup_edit.$what');
  }

  void _startPickupEdit() {
    if (_leaving || _editingPickup || _match.matchCount > 0) return;
    _logEdit('open');
    _editingPickup = true;
    // A finger may still be on the sheet that goes away now.
    _sheetMoving = false;
    _editTarget = _pickupPosition;
    _editZoom = 16;
    _editOpened = false;
    _editMoving = false;
    _editOpenTimer?.cancel();
    _editOpenTimer = Timer(_editOpening, _editIsOpen);
    _editAddress = _shortPlace(_pickupAddress);
    _editAddressAt = _pickupPosition;
    _editSettling = false;
    _editHeight = null;
    _editQuote = null;
    _editSeq++;
    _loadMapBits();
    setState(() {});
    unawaited(
      _sendEditCamera(
        CameraUpdate.newLatLngZoom(_editCameraFor(_pickupPosition, 16), 16),
      ),
    );
  }

  void _onEditCameraMove(CameraPosition position) {
    if (!_editingPickup) return;
    _editZoom = position.zoom;
    // The ground under the pin, not the middle of the map.
    _editTarget = setPickupPointAbove(
      position.target,
      position.zoom,
      _editPinAboveCentre,
    );
    _editQuote = null;
    // An answer for the place before is not this place's.
    _editSeq++;
    if (_editSettling && _editMoving) return;
    _editSettling = true;
    _editMoving = true;
    setState(() {});
  }

  /// How long Confirm waits for the address of the pin's place (as Set
  /// pickup); then the place is named by its coordinates.
  static const Duration _editAddressWait = Duration(seconds: 3);

  bool _editNear(LatLng a, LatLng b) =>
      GeoDistance.metersBetween(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      ) <
      5;

  void _nameEditPlace(String address, LatLng at) {
    _editAddress = address;
    _editAddressAt = at;
  }

  Future<void> _onEditCameraIdle() async {
    if (!_editingPickup) return;
    if (_editMoving) {
      setState(() => _editMoving = false);
      _editIsOpen();
    }
    final seq = ++_editSeq;
    final target = _editTarget;
    final point = GeoPoint(target.latitude, target.longitude);
    final lookup = _pickupEditor.addressAt(point);
    String? address;
    var late = false;
    try {
      address = await lookup.timeout(_editAddressWait);
    } on TimeoutException {
      late = true;
    }
    if (!mounted || seq != _editSeq) return;
    if (!isUnusablePickupLabel(address)) {
      _nameEditPlace(address!, target);
    } else if (!_editNear(_editAddressAt, target)) {
      // No street known here: never the street of another place.
      _nameEditPlace(droppedPinPickupAddress(target), target);
    }
    _editSettling = false;
    setState(() {});
    if (late) {
      unawaited(
        lookup.then((address) {
          if (!mounted || seq != _editSeq || _editBusy) return;
          if (isUnusablePickupLabel(address)) return;
          setState(() => _nameEditPlace(address!, target));
        }),
      );
    }
    if (!_editBeyond) return;
    final ride = _ownedRide;
    if (ride == null) return;
    final quote = await _pickupEditor.quote(ride, _editAddress, point);
    if (!mounted || seq != _editSeq) return;
    setState(() => _editQuote = quote);
  }

  /// Job 19: the block came or ended during the search. What the server
  /// refuses now goes at once.
  void _onBlockChanged() {
    if (!mounted) return;
    _syncRaise();
    if (RiderModeration.noRideChanges) {
      _closeUpgradePopup();
      if (_editingPickup) _endPickupEdit();
    }
    _loadMapBits();
    setState(() {});
  }

  /// [back]: the map goes back to the search's own view.
  void _endPickupEdit({String by = 'close', bool back = true}) {
    if (!_editingPickup) return;
    _logEdit(by);
    _editOpenTimer?.cancel();
    _editingPickup = false;
    _editSettling = false;
    _editQuote = null;
    _editBusy = false;
    _editMoving = false;
    _editSeq++;
    _loadMapBits();
    setState(() {});
    if (!back) return;
    // Once the map has its limits back.
    unawaited(
      WidgetsBinding.instance.endOfFrame.then((_) {
        if (!mounted) return;
        _fitRoute();
        WidgetsBinding.instance.scheduleFrame();
      }),
    );
  }

  Future<void> _confirmPickupEdit() async {
    final ride = _ownedRide;
    if (ride == null || _editBusy || _editSettling) return;
    final beyond = _editBeyond;
    if (beyond && _editQuote == null) return;
    setState(() => _editBusy = true);
    final point = GeoPoint(_editTarget.latitude, _editTarget.longitude);
    final updated = await _pickupEditor.apply(
      context,
      ride,
      _editAddress,
      point,
      beyond ? _editQuote : null,
    );
    if (!mounted) return;
    if (updated == null) {
      setState(() => _editBusy = false);
      return;
    }
    _applyRouteChange(updated);
    _endPickupEdit(by: 'confirm');
    showRouteUpdated(
      context,
      driverAssigned: false,
      paymentMethod: _payment.label,
      differenceKr: lastRouteDifferenceKr ?? updated.price - ride.price,
      currency: updated.currency,
      // PROMOTIONS price: the new price the rider pays.
      newPrice: beyond ? updated.payPrice : null,
    );
  }

  Future<void> _searchPickup() async {
    final ride = _ownedRide;
    if (ride == null) return;
    final picked = await _pickupEditor.search(context, ride);
    if (!mounted || picked == null) return;
    _editTarget = LatLng(picked.point.latitude, picked.point.longitude);
    _nameEditPlace(picked.address, _editTarget);
    await _sendEditCamera(
      CameraUpdate.newLatLng(_editCameraFor(_editTarget, _editZoom)),
    );
    if (mounted) unawaited(_onEditCameraIdle());
  }

  void _recenterOnRider() {
    final fix = _riderFix;
    final target = fix != null
        ? LatLng(fix.latitude, fix.longitude)
        : _pickupPosition;
    // Owner 2026-12-23: to the place and close to it; closer stays closer.
    final zoom = math.max(16.0, _editZoom);
    unawaited(
      _sendEditCamera(
        CameraUpdate.newLatLngZoom(_editCameraFor(target, zoom), zoom),
      ),
    );
  }

  /// The free zone: a circle of `maxPickupMoveMeters` round the booked
  /// pickup, the map outside it dimmed.
  Set<Circle> get _editCircles => !_editingPickup
      ? const <Circle>{}
      : {
          Circle(
            circleId: const CircleId('pickup-free-zone'),
            center: _pickupPosition,
            radius: _maxPickupMeters.toDouble(),
            strokeWidth: 2,
            strokeColor: AppColor.blue.withValues(alpha: 0.55),
            fillColor: Colors.white.withValues(alpha: 0.18),
          ),
        };

  Set<Polygon> get _editPolygons {
    if (!_editingPickup) return const <Polygon>{};
    final c = _pickupPosition;
    final r = _maxPickupMeters.toDouble();
    final dLat = r / 111320;
    final dLng = r / (111320 * math.cos(c.latitude * math.pi / 180));
    return {
      Polygon(
        polygonId: const PolygonId('pickup-free-zone-dim'),
        points: [
          LatLng(c.latitude - 1, c.longitude - 1),
          LatLng(c.latitude - 1, c.longitude + 1),
          LatLng(c.latitude + 1, c.longitude + 1),
          LatLng(c.latitude + 1, c.longitude - 1),
        ],
        holes: [
          [
            for (var i = 0; i < 48; i++)
              LatLng(
                c.latitude + dLat * math.sin(2 * math.pi * i / 48),
                c.longitude + dLng * math.cos(2 * math.pi * i / 48),
              ),
          ],
        ],
        strokeWidth: 0,
        fillColor: const Color(0x2E1D252C),
        consumeTapEvents: false,
      ),
    };
  }

  /// "+16 kr" beside the pin, once the move beyond the zone is priced.
  String? get _editExtra {
    final quote = _editQuote;
    if (!_editBeyond || quote == null) return null;
    return '+${formatMajor(quote.differenceKr, quote.currency)}';
  }

  /// The edit mode's layers over the map: the centred pin, ✕, the
  /// my-location button and the compact card.
  /// Another height of the screen (a tablet turned, a browser window): the
  /// pin stands elsewhere, so the map follows and the place stays.
  void _keepEditPlace(double height) {
    final before = _editHeight;
    _editHeight = height;
    if (before == null || before == height) return;
    final place = _editTarget;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editingPickup) return;
      unawaited(
        _sendEditCamera(
          CameraUpdate.newLatLng(_editCameraFor(place, _editZoom)),
        ),
      );
    });
  }

  List<Widget> _editLayers(MediaQueryData media) {
    _keepEditPlace(media.size.height);
    final quote = _editBeyond ? _editQuote : null;
    return [
      Positioned.fill(
        child: PickupEditPin(
          tipY: _editPinY(media.size.height),
          place: _editSettling ? null : _editAddress,
          // The opening move is the app's own: the pin stands.
          moving: _editMoving && _editOpened,
          extra: _editExtra,
        ),
      ),
      Positioned(
        top: media.padding.top + 8,
        left: 12,
        child: PointerInterceptor(
          child: MoveraIconButton.round(
            key: const ValueKey('pickup-edit-close'),
            icon: Icons.close_rounded,
            onPressed: _endPickupEdit,
            label: MaterialLocalizations.of(context).closeButtonTooltip,
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: PointerInterceptor(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 12, 16),
                child: MoveraIconButton.round(
                  key: const ValueKey('pickup-edit-my-location'),
                  icon: Icons.my_location_rounded,
                  onPressed: _recenterOnRider,
                  label: context.l10n.recenterMap,
                ),
              ),
              MapCover(
                covers: _covers,
                child: PickupEditCard(
                  address: _editAddress,
                  busy: _editBusy || _editSettling,
                  oldPrice: quote?.oldPriceKr,
                  newPrice: quote?.newPriceKr,
                  currency: quote?.currency ?? _match.currency,
                  // Fable research M1: the extra card hold, never for cash.
                  cardHold: isCashPayment(_payment.value)
                      ? null
                      : quote?.cardHold,
                  onSearch: () => unawaited(_searchPickup()),
                  onConfirm: _editBeyond && quote == null
                      ? null
                      : () => unawaited(_confirmPickupEdit()),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  // ---- pulled-up sheet: round quick actions ----

  /// Opens [page] over the parked map, like the route screen.
  Future<void> _coverWith(Future<void> Function() open) async {
    if (_pickupEditOpen || _leaving) return;
    AppScope.instance.maps.detach(owner: MapOwners.finding);
    setState(() {
      _mapParked = true;
      _pickupEditOpen = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await open();
    if (!mounted) return;
    setState(() {
      _mapParked = false;
      _pickupEditOpen = false;
    });
    _drainDeferredNavigation();
  }

  /// v0.18.192 (owner 2026-11-30): the game closes itself when a driver
  /// accepts (Movera Race in the card, owner 2026-12-03).
  void _syncGameActive() {
    final on = _match.matchCount == 0 && !_leaving;
    if (on || !_race.open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _race.close();
    });
  }

  /// The zone's cards of this ride (see [_payInCarCard]).
  List<SearchingCardSettings> _shownCards(SearchingSheetSettings sheet) =>
      rideCards(
        sheet,
        withPayCard: _payInCarCard,
        method: _payName.name,
        l10n: context.l10n,
      );

  /// The Smart Stack card buttons (contract.json#searchingSheet.stack):
  /// safety -> Safety Kit, payment -> pay in the car info, places -> Saved
  /// places, game -> Movera Race inside the card. The round quick actions row is gone
  /// (owner 2026-11-30; the Safety Kit button stays on the map).
  void _cardAction(String id) {
    switch (id) {
      case 'safety':
        unawaited(
          showRideSafetyKit(
            context,
            rideId: _match.ride.rideId,
            driverAssigned: false,
          ),
        );
      case 'payment':
        unawaited(
          _payName.name == null ? showPayInCarInfo(context) : _openDetails(),
        );
      case 'places':
        unawaited(
          _coverWith(
            () => Navigator.push<void>(
              context,
              RightToLeftTransition(SavedPlaces()),
            ),
          ),
        );
      case 'game':
        _race.openGame(
          frontIsGame: moveraRaceFrontIsGame(
            _raceCardStackKey,
            _shownCards(
              SearchingSheetSettings.current,
            ).map((c) => c.id).toList(),
          ),
        );
    }
  }
}
