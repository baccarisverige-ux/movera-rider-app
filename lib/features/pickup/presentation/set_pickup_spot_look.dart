part of 'set_pickup_page.dart';

// Owner 2026-12-23 (decisions 159 to 181, picture
// set-pickup-approved-3-2026-12-23.png and, for a new place and the moving
// map, set-pickup-same-shape-4-2026-12-23.png): Set pickup for every place
// that is not an airport. The sizes are the picture's, in points.
//
// 1. A place the rider used before: its card, and "Choose on the map".
// 2. A new place: "Drag map to move pin" and the address by the pin.
// 3. While the map moves: as 2, with the blue line and the grey button.
//
// At rest nothing else shows; pulled up (or a tap on the title) the sheet
// also has the destination, the pickup spots, the bags and the payment.

const Color _spotGrey = Color(0xFFF3F3F3);
const Color _spotGreyInk = Color(0xFFA6A6A6);
const Color _spotText = Color(0xFF111111);
const Color _spotSub = Color(0xFF4B4B4B);
const Color _spotBlue = Color(0xFF1B54C8);

final RegExp _spotPostcode = RegExp(r'^\d[\d ]{2,}\s*');
final RegExp _spotHouseNumber = RegExp(
  r'\s+\d+\s*[A-Za-z]?$|^\d+(\s?(bis|ter))?,?\s+',
);

/// Where Google's logo starts in the owner's picture.
const double _logoLeft = 21;

const BoxShadow _spotRound = BoxShadow(
  color: Color(0x1A000000),
  blurRadius: 12,
  offset: Offset(0, 2),
);

extension _SetPickupSpotLook on _SetPickupPageState {
  bool get _spotLook =>
      SetPickupPage.optionA && SetPickupPage.spotLook && _airport == null;

  /// State 1 of the picture.
  bool get _showsPlaceUsedBefore =>
      _spotLook && _usedBefore && !_choosing && !_mapMoving;

  // ---- What the screen knows ----

  /// The pin's place is one the rider was picked up at before.
  Future<void> _checkUsedBefore() async {
    final generation = ++_usedGeneration;
    var used = false;
    if (_usable && !_addressIsStale) {
      try {
        used = await _spotsController.usedBefore(
          at: _center,
          address: _address,
        );
      } catch (_) {
        // The phone's list cannot be read: a new place.
      }
    }
    if (!mounted || generation != _usedGeneration) return;
    if (used != _usedBefore) {
      // ignore: invalid_use_of_protected_member
      setState(() => _usedBefore = used);
    }
    await _loadWalk();
  }

  /// The camera moved. The first reports of a phone's map (a hair, nobody
  /// touched it) are not a move.
  void _spotMapMoves() {
    if (_mapMoving || _ownMove || _staged || !_spotLook) return;
    if (setPickupCircleMeters(_center, _routeStart) < 3) return;
    // ignore: invalid_use_of_protected_member
    setState(() {
      _mapMoving = true;
      _forgetWalk();
    });
  }

  /// The map rests. Dragged to another place: the rider chooses on the map.
  void _spotMapRests() {
    if (_staged) return;
    final dragged = _isAwayFrom(_center, _routeStart);
    if (!_mapMoving && !dragged) {
      if (_walk != null && (_walkZoom - _zoom).abs() > .2) {
        // ignore: invalid_use_of_protected_member
        setState(() => _walkZoom = _zoom);
      }
      return;
    }
    // ignore: invalid_use_of_protected_member
    setState(() {
      _mapMoving = false;
      if (dragged) _choosing = true;
    });
    if (!dragged) unawaited(_loadWalk());
  }

  void _chooseOnMap() {
    HapticFeedback.selectionClick();
    // ignore: invalid_use_of_protected_member
    setState(() {
      _choosing = true;
      _forgetWalk();
    });
  }

  /// The app moves the camera so that the pin keeps its ground.
  void _zoomTo(double zoom) {
    final map = _map;
    if (map == null || (zoom - _zoom).abs() < .05) return;
    _ownMove = true;
    unawaited(
      map
          .animateCamera(
            CameraUpdate.newLatLngZoom(
              setPickupCameraFor(_center, zoom, _pinAboveCentrePx),
              zoom,
            ),
            duration: SetPickupZoom.closerIn,
          )
          .catchError((Object _) {}),
    );
  }

  /// The rider has not zoomed himself yet.
  bool get _zoomAsOpened =>
      (_zoom - SetPickupZoom.near).abs() < .05 ||
      (_zoom - SetPickupZoom.opened).abs() < .05;

  void _comeCloserSoon() {
    _closerTimer?.cancel();
    if (!_spotLook) return;
    _closerTimer = Timer(SetPickupZoom.closerAfter, () {
      _closerTimer = null;
      if (!mounted || !_spotLook || _staged || _held) return;
      if (_moving || !_zoomAsOpened) return;
      if (_walk != null) {
        _showWholeWalk();
      } else {
        _zoomTo(SetPickupZoom.near);
      }
    });
  }

  /// The camera of the zoom-out before a payment screen: around the pickup,
  /// which stays where it stands on the screen.
  CameraUpdate _bookingCamera(double by) {
    if (by != D15Timing.searchZoomBy) return CameraUpdate.zoomBy(by);
    final zoom = math.max(
      math.min(_zoom + by, D15Timing.searchZoomEnd),
      math.min(_zoom, 3.0),
    );
    return CameraUpdate.newLatLngZoom(
      setPickupCameraFor(_center, zoom, _pinAboveCentrePx),
      zoom,
    );
  }

  // ---- The address, in the picture's words ----

  /// A real street or place; null while it is looked up or not known.
  String? get _knownPlace {
    if (_resolving || _addressIsStale) return null;
    if (needsDroppedPinLabel(_address) || isDroppedPinLabel(_address)) {
      return null;
    }
    return pickupSpotStreet(L10n.place(_address));
  }

  /// "Klockarvägen 37", or what is known instead of it.
  String get _placeLine =>
      _knownPlace ??
      (_resolving ? context.l10n.findingTheAddress : L10n.place(_address));

  /// "Klockarvägen 37" -> "Klockarvägen".
  String get _streetOnly {
    final place = _placeLine;
    final street = place.replaceFirst(_spotHouseNumber, '').trim();
    return street.isEmpty ? place : street;
  }

  /// "Klockarvägen 37, 151 38 Södertälje" -> "Södertälje".
  String? get _town {
    if (_knownPlace == null) return null;
    for (final part in L10n.place(_address).split(',').skip(1)) {
      final town = part.trim().replaceFirst(_spotPostcode, '').trim();
      if (town.isNotEmpty) return town;
    }
    return null;
  }

  TextStyle _s(
    double size,
    double line, {
    FontWeight weight = FontWeight.w400,
    Color color = _spotText,
    double spacing = 0,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: line / size,
    letterSpacing: spacing,
  );

  // ---- On the map ----

  static const double _backSize = 48;

  static double _backTop(MediaQueryData media) =>
      media.padding.top + (media.padding.top < 40 ? 8 : 0);

  Widget _backButton(MediaQueryData media) => Positioned(
    top: _backTop(media),
    left: 16,
    child: PointerInterceptor(
      child: Semantics(
        button: true,
        label: context.l10n.back,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [_spotRound],
          ),
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              key: const ValueKey('set-pickup-back'),
              customBorder: const CircleBorder(),
              onTap: () {
                if (!_held) Navigator.pop(context);
              },
              child: const SizedBox.square(
                dimension: _backSize,
                child: Center(
                  child: SetPickupIcon(SetPickupIconKind.back, size: 22),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// "Pickup at Klockarvägen 37", only while the pin stands on the ground.
  Widget _pickupLabel(MediaQueryData media, double pinY) => Positioned(
    left: 16,
    right: 16,
    bottom:
        media.size.height -
        (pinY - _PickupPin.tipOffset) +
        SetPickupLabel.overPin,
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: _lift,
        builder: (context, _) {
          final place = _knownPlace;
          if (place == null || _mapMoving || _staged || !_lift.isDismissed) {
            return const SizedBox.shrink();
          }
          return Center(
            child: SetPickupLabel(
              key: const ValueKey('set-pickup-label'),
              text: context.l10n.pickupLabelAt(place),
              style: _s(14, 18, weight: FontWeight.w600, color: Colors.white),
            ),
          );
        },
      ),
    ),
  );

  /// The satellite button: the globe at the top right, on the back arrow's
  /// line, its right edge 16 points from the screen's (owner 2026-12-23,
  /// decision 218); 44 to touch.
  Widget _globeButton(MediaQueryData media) => Positioned(
    top: _backTop(media) + (_backSize - _touch) / 2,
    right: _touchRight,
    child: PointerInterceptor(
      child: Semantics(
        button: true,
        toggled: _satellite,
        label: context.l10n.setPickupMapLayers,
        child: GestureDetector(
          key: const ValueKey('set-pickup-layers'),
          behavior: HitTestBehavior.opaque,
          // ignore: invalid_use_of_protected_member
          onTap: () => setState(() => _satellite = !_satellite),
          child: SizedBox.square(
            dimension: _touch,
            child: Stack(
              children: [
                Positioned(
                  left:
                      _touch -
                      (16 - _touchRight) -
                      SmallGlobe.earthDiameter -
                      SmallGlobe.earthLeft,
                  bottom: _touch / 2 - SmallGlobe.middleUp,
                  child: SmallGlobe(still: _globeStill),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// The area one can touch of the two small buttons at the right, and where
  /// it ends.
  static const double _touch = 44;
  static const double _touchRight = 4;

  /// My location (owner 2026-12-23, decisions 216 and 218): as big as the
  /// globe, on the line of Google's logo, 16 points from the edge like the
  /// cards; 44 to touch.
  Widget _hereButton() => Semantics(
    button: true,
    label: context.l10n.myLocation,
    child: GestureDetector(
      key: const ValueKey('set-pickup-my-location'),
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_useCurrentLocation()),
      child: SizedBox.square(
        dimension: _touch,
        child: Stack(
          children: [
            Positioned(
              right: 16 - _touchRight,
              bottom:
                  LogoOverSheet.logoMiddle +
                  LogoOverSheet.legalRoom -
                  SmallGlobe.earthDiameter / 2,
              child: Container(
                key: const ValueKey('set-pickup-my-location-circle'),
                width: SmallGlobe.earthDiameter,
                height: SmallGlobe.earthDiameter,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [_spotRound],
                ),
                child: const SetPickupIcon(
                  SetPickupIconKind.here,
                  size: SmallGlobe.earthDiameter * .56,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _overSheetRow() => Align(
    alignment: Alignment.centerRight,
    heightFactor: 1,
    child: Padding(
      padding: const EdgeInsets.only(right: _touchRight),
      child: PointerInterceptor(child: _hereButton()),
    ),
  );

  // ---- The sheet ----

  /// How much of the screen the sheet may take at rest.
  static const double _restPart = 1 - SetPickupPage.pinFraction - .03;

  Widget _spotSheetView(MediaQueryData media) {
    final used = _showsPlaceUsedBefore;
    final side = used ? 16.0 : 24.0;
    final home = media.padding.bottom;
    BoxDecoration part(double shadowY) => BoxDecoration(
      color: Colors.white,
      boxShadow: used
          ? [
              BoxShadow(
                color: const Color(0x0D000000),
                blurRadius: 8,
                offset: Offset(0, shadowY),
              ),
            ]
          : null,
    );
    // Large text: the title may take half a small phone, so it scrolls too.
    final large = media.textScaler.scale(1) >= _largeTextFromA;
    final header = DecoratedBox(
      decoration: part(2),
      child: used ? _usedHeader() : _newHeader(),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _overSheetRow(),
        PointerInterceptor(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: _onSheetDragStart,
            onVerticalDragUpdate: _onSheetDrag,
            onVerticalDragEnd: _onSheetDragEnd,
            onVerticalDragCancel: () => _sheetDragging = false,
            child: MapCover(
              covers: _covers,
              child: AnimatedBuilder(
                animation: _sheet,
                builder: (context, child) => ConstrainedBox(
                  constraints: BoxConstraints(
                    // At rest the pin always stands free over the sheet.
                    maxHeight:
                        media.size.height *
                        (_SetPickupPageState._maxSheetPart * _sheet.value +
                            _restPart * (1 - _sheet.value)),
                  ),
                  child: child,
                ),
                child: Container(
                  key: const ValueKey('set-pickup-sheet'),
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(used ? 18 : 0),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!large) header,
                      Flexible(
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (large) header,
                              // As Confirm: never held under 2.0, so a word
                              // stays whole in a card on a small phone.
                              MediaQuery.withClampedTextScaling(
                                maxScaleFactor:
                                    _SetPickupSheetA._confirmMaxTextScaleA,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: used ? _usedCards() : [_newCard()],
                                ),
                              ),
                              ..._pulledUpRows(),
                            ],
                          ),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(
                          side,
                          used ? 16 : 20,
                          side,
                          home > 0 ? home + 1 : 16,
                        ),
                        decoration: part(-2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [_priceNoticeA(), _confirmButtonA()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The title opens and closes the sheet, as today's handle did.
  Widget _title(String below, double gap) => GestureDetector(
    key: const ValueKey('set-pickup-handle'),
    behavior: HitTestBehavior.opaque,
    onTap: () => _settleSheet(_sheet.value < .5),
    // Large text: the title is large already, and the map needs its room.
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            Text(
              context.l10n.confirmPickupSpot,
              textAlign: TextAlign.center,
              style: _s(19.5, 24, weight: FontWeight.w700, spacing: -.3),
            ),
            SizedBox(height: gap),
            Text(
              below,
              key: const ValueKey('set-pickup-line'),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _s(15.5, 20, color: _spotSub),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _usedHeader() => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(64, 13, 64, 12),
        child: _title(_placeLine, 3),
      ),
      Positioned(
        top: 14.5,
        right: 18.5,
        child: Semantics(
          button: true,
          label: context.l10n.searchAddress,
          child: GestureDetector(
            key: const ValueKey('set-pickup-search'),
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(_searchAddress()),
            child: const SizedBox.square(
              dimension: 44,
              child: Center(
                child: SetPickupIcon(SetPickupIconKind.search, size: 21),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _newHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 25, 20, 11),
    child: _title(context.l10n.pickupDragMapToMovePin, 4),
  );

  List<Widget> _usedCards() {
    final walk = _walk;
    return [
      Container(
        key: const ValueKey('set-pickup-used-card'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        constraints: BoxConstraints(minHeight: walk == null ? 56 : 69),
        padding: const EdgeInsets.fromLTRB(13, 9, 10, 9),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black, width: 3),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(_streetOnly, style: _s(16, 20, weight: FontWeight.w500)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF2FD),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      context.l10n.pickupSpotPreviouslyUsed,
                      style: _s(
                        12.5,
                        20,
                        weight: FontWeight.w500,
                        color: _spotBlue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (walk != null) _walkMinutes(walk.minutes),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: _tapCard(
          key: const ValueKey('set-pickup-choose-on-map'),
          onTap: _chooseOnMap,
          minHeight: 56,
          padding: const EdgeInsets.fromLTRB(11, 8, 14, 8),
          child: Row(
            children: [
              const SetPickupIcon(SetPickupIconKind.pin, size: 32),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  context.l10n.pickupChooseOnTheMap,
                  style: _s(16, 20, weight: FontWeight.w500),
                ),
              ),
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFF0F0F0),
                  shape: BoxShape.circle,
                ),
                child: const SetPickupIcon(SetPickupIconKind.next, size: 11),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _walkMinutes(int minutes) => Semantics(
    label: context.l10n.pickupWalkSpoken(minutes),
    excludeSemantics: true,
    child: Padding(
      key: const ValueKey('set-pickup-walk-minutes'),
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-2, 0),
            child: const SetPickupIcon(SetPickupIconKind.walk, size: 19),
          ),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              context.l10n.pickupWalkMinutes(minutes),
              style: _s(
                14,
                20,
                weight: FontWeight.w500,
                color: const Color(0xFF333333),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tapCard({
    required Key key,
    required VoidCallback onTap,
    required double minHeight,
    required EdgeInsets padding,
    required Widget child,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _spotGrey, width: 2),
    );
    return Semantics(
      button: true,
      child: Material(
        color: Colors.white,
        shape: shape,
        child: InkWell(
          key: key,
          customBorder: shape,
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            padding: padding + const EdgeInsets.all(2),
            alignment: Alignment.centerLeft,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _newCard() => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: _tapCard(
          key: const ValueKey('set-pickup-address-row'),
          onTap: () => unawaited(_searchAddress()),
          minHeight: 62,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: _nearPlace(),
        ),
      ),
      if (_mapMoving)
        const Positioned(
          key: ValueKey('set-pickup-moving-line'),
          top: 0,
          left: 0,
          right: 0,
          child: SetPickupMovingLine(),
        ),
    ],
  );

  Widget _nearPlace() {
    final place = _knownPlace;
    final town = _town;
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                place == null
                    ? _placeLine
                    : context.l10n.pickupNearPlace(place),
                style: _s(16, 20, weight: FontWeight.w500),
              ),
              if (town != null) ...[
                const SizedBox(height: 2),
                Text(town, style: _s(14, 18, color: const Color(0xFF222222))),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          label: context.l10n.searchAddress,
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: _spotGrey,
              shape: BoxShape.circle,
            ),
            child: const SetPickupIcon(SetPickupIconKind.search, size: 21),
          ),
        ),
      ],
    );
  }

  /// What today's sheet shows when it is pulled up, and the destination
  /// (the bar at the top is a round button now).
  List<Widget> _pulledUpRows() => [
    for (final (start, end, row) in [
      (0.0, 0.5, _destinationRow()),
      (0.15, 0.75, _insetA(_spotChipsA())),
      (0.25, 0.85, _hairlineA(indent: _aIconColumn + _aIconGap)),
      (0.25, 0.85, _insetA(_bagsRowA())),
      (0.4, 1.0, _hairlineA(indent: _aIconColumn + _aIconGap)),
      (0.4, 1.0, _insetA(_payRowA())),
    ])
      _reveal(
        start,
        end,
        Padding(padding: const EdgeInsets.only(left: 20), child: row),
      ),
  ];

  Widget _destinationRow() {
    final via = viaStopsLine(widget.stops);
    return _insetA(
      _rowA(
        key: const ValueKey('set-pickup-destination'),
        leading: const Icon(Icons.flag_outlined, size: 21, color: _aInk),
        title: Text(L10n.place(widget.destinationAddress), style: _a(15.5)),
        subtitle: via == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  via,
                  key: const ValueKey('set-pickup-via-stops'),
                  style: _a(13, color: _aGrey),
                ),
              ),
      ),
    );
  }
}
