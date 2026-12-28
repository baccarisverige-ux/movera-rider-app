part of 'home.dart';

extension _HomeMapControls on _HomeState {
  /// Owner 2026-10-31 (rider-pin SPEC): the flat pin, and the tilted pucks
  /// when the pin leans with the camera
  /// ([MoveraRiderPuckMarker.tiltsWithCamera]), all at the screen's pixel
  /// ratio so they are sharp.
  Future<void> _prepareLocationPuckIcons() async {
    // Read from the platform, not the widget tree: this also runs from
    // initState's first-fix path.
    final ratio =
        WidgetsBinding
            .instance
            .platformDispatcher
            .implicitView
            ?.devicePixelRatio ??
        markerPixelRatio;
    if (_pins[0] == null) {
      _pins[0] ??= await _HomeState._drawPin(0, ratio);
    }
    if (_halo == null) {
      final halo = await RiderAccuracyHalo.createVisual(pixelRatio: ratio);
      halo.image.dispose();
      _halo ??= halo.icon;
    }
    if (_tiltPinsStarted || !MoveraRiderPuckMarker.tiltsWithCamera) return;
    _tiltPinsStarted = true;
    unawaited(() async {
      for (
        var tilt = MoveraRiderPuckMarker.tiltStep;
        tilt <= 70;
        tilt += MoveraRiderPuckMarker.tiltStep
      ) {
        _pins[tilt] = await _HomeState._drawPin(tilt, ratio);
      }
      // A tilted camera got the flat pin while the pucks were drawn.
      if (mounted && _paintedPinBucket != _pinBucket) {
        _updateLocationVisuals();
      }
    }());
  }

  /// Paints the rider's pin: a screen-fixed bitmap, the same size at every
  /// zoom ("Blue must be same in all zoom steps"). It is round, so the
  /// heading does not turn it (no cone). Owner 2026-12-12: with
  /// [RiderPositionDot.enabled] the zoom-driven dot paints instead.
  void _updateLocationVisuals() {
    if (RiderPositionDot.enabled) {
      _paintPositionDot();
      return;
    }
    final target = _currentLatLng;
    var bucket = _pinBucket;
    if (_pins[bucket] == null) bucket = 0;
    final icon = _pins[bucket];
    if (!mounted || target == null || icon == null) return;
    _paintedPinBucket = bucket;
    _locationCtl.paintUserPuck(
      target: target,
      icon: icon,
      heading: 0,
      anchor: MoveraRiderPuckMarker.anchorFor(bucket.toDouble()),
      haloIcon: _halo,
    );
  }

  /// Owner 2026-12-12 (dot animation): the zoom step of [RiderPositionDot].
  /// Reduce motion snaps it to far or near.
  int get _dotStep => RiderPositionDot.stepFor(
    RiderPositionDot.phaseFor(
      _locationCtl.lastMapZoom,
      reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
    ),
  );

  /// The beam is turned by the marker, against the map's bearing, so a
  /// turned map repaints it on every camera move.
  bool get _beamFollowsBearing =>
      RiderPositionDot.enabled &&
      _locationCtl.hasArcHeading &&
      !kIsWeb &&
      _locationCtl.lastMapBearing != 0;

  /// The dot, its accuracy circle and the orientation arc with the beam,
  /// as screen-fixed markers drawn for the camera's zoom step.
  void _paintPositionDot() {
    final target = _currentLatLng;
    if (!mounted || target == null) return;
    final step = _dotStep;
    final compass = _locationCtl.hasArcHeading;
    final icons = RiderPositionDot.iconsFor(
      step,
      MediaQuery.maybeDevicePixelRatioOf(context) ?? markerPixelRatio,
      headingDegrees: compass ? _locationCtl.heading : null,
      onReady: () {
        if (mounted) _updateLocationVisuals();
      },
    );
    if (icons == null) return;
    _paintedPinBucket = 1000 + step;
    // The web ignores marker rotation: there the heading is in the bitmap.
    final turn = kIsWeb
        ? 0.0
        : _locationCtl.heading - _locationCtl.lastMapBearing;
    _locationCtl.paintUserPuck(
      target: target,
      icon: icons.pin,
      heading: 0,
      haloIcon: icons.circle,
      beamIcon: icons.beam,
      beamRotation: (turn % 360 + 360) % 360,
    );
  }

  /// The pin bitmap the camera's tilt (or, for the dot, zoom) asks for.
  int get _pinBucket => RiderPositionDot.enabled
      ? 1000 + _dotStep
      : MoveraRiderPuckMarker.tiltsWithCamera
      ? MoveraRiderPuckMarker.tiltBucket(_locationCtl.lastMapTilt)
      : 0;

  Future<bool> _startHeadingTracking({bool fromTap = false}) {
    return _locationCtl.startHeading(
      fromTap: fromTap,
      isMounted: () => mounted,
      onHeading: (heading) {
        _locationHeading = heading;
        _hasCompassHeading = true;
        _updateLocationVisuals();
      },
    );
  }

  /// North-up, like the driver app's Home locate: the map does not turn
  /// with the compass; the puck shows the heading.
  Future<void> _flyToUser(LatLng target, {required bool follow}) {
    return AppScope.instance.maps.animateCamera(
      GeoPoint(target.latitude, target.longitude),
      zoom: homeOpeningZoom,
      bearing: 0,
      follow: follow,
    );
  }

  void _loadMarkers() {
    _locationCtl.clearOverlays();
  }

  /// Room the promotion ticket takes at the low and middle snaps.
  double get _promotionExtra =>
      _promotion == null ? 0 : PromotionTicket.height + ResSize.h * 10;

  /// APPLEBAR 1.3 (owner 2026-12-08, IMG_9670/9671): the down stop shows
  /// Where to?, Home/Work/Add and the whole Plan ahead card, the card's
  /// bottom 12 pt above the bar's visible top. Its height comes from the
  /// laid-out content ([_downContentPx], measured after a frame): the 23 pt
  /// top gap with the grab line, the content down to the card's bottom, and
  /// the screen bottom to the content end (bar top + 12). It never rises
  /// above [_downCapFraction] of the screen; above that the card is cut at
  /// the content end (never under the bar) and is reached at full.
  double get _sheetMinPixels {
    final content = _downContentPx;
    if (content == null) return _sheetMinPixelsBeforeMeasure;
    return math.min(_downUncappedPixels(content), _downCapPixels);
  }

  double _downUncappedPixels(double content) =>
      HomeSheetGap.collapsed +
      content +
      HomeSheetScroll.contentEndFromBottom(
        MediaQuery.paddingOf(context).bottom,
      );

  /// The down stop's top limit: 65 % of the screen, so at least 35 % of the
  /// map (the pin, the start of a route) stays in view (Fable 2026-12-08).
  static const double _downCapFraction = 0.65;

  double get _downCapPixels =>
      MediaQuery.sizeOf(context).height * _downCapFraction;

  /// True when the content is taller than the cap allows (the card is cut).
  bool get _downCapped {
    final content = _downContentPx;
    return content != null && _downUncappedPixels(content) > _downCapPixels;
  }

  // Owner 2026-12-03: plus however much higher the floating pill sits on a
  // phone with a bottom inset, so the "Where to?" card stays clear of it.
  // APPLEBAR 1.3: only the first frame, before the content is measured.
  double get _sheetMinPixelsBeforeMeasure =>
      ResSize.h * _HomeState._sheetMinHeight +
      _promotionExtra +
      HomeSheetScroll.barRise(MediaQuery.paddingOf(context).bottom);

  // Owner 2026-12-03 (Fable round 2): the middle stop grows by the same
  // rise, so the saved-place chips stay clear of the fade too.
  double get _sheetMidPixels =>
      ResSize.h * _HomeState._sheetMaxHeight +
      _promotionExtra +
      HomeSheetScroll.barRise(MediaQuery.paddingOf(context).bottom);

  /// Home sheet v3e (Fable on step 1): stop 3's top is the midpoint between
  /// stop 2's top and the status bar + 8. It never depends on where full is
  /// (step 3 moves full to the very top).
  /// Not a rest since the 2 stops (APPLEBAR 1.3); kept for #766's
  /// three-rest code (Rule 21).
  double get _sheetMid2Pixels {
    final screen = MediaQuery.sizeOf(context).height;
    final ceiling = MediaQuery.paddingOf(context).top + ResSize.h * 8;
    final stop2Top = screen - _sheetMidPixels;
    return screen - (stop2Top + ceiling) / 2;
  }

  /// Owner round 1: the web map ignores pointers while the sheet covers it.
  /// Told once the sheet settles, not on every drag offset (each call
  /// reaches the platform view and could nudge the map mid-drag); the
  /// sheet itself never lets a pointer through to the map meanwhile.
  void _syncWebOverlay(double offset) {
    if (_mapParked.value) return;
    final covering = offset > _sheetMinPixels + 12;
    if (covering == _webOverlayCovering) return;
    _webOverlayCovering = covering;
    setWebOverlayOpen(covering);
  }

  Future<void> _animateHomeSheetTo(
    SheetOffset target, {
    Duration duration = HomeSheetMotion.duration,
    Curve curve = const HomeSpringCurve(),
  }) => _sheetCtl.animateTo(target, duration: duration, curve: curve);

  /// Selects a bottom tab (owner 2026-12-04, one still bar; Fable step 5).
  /// No route is pushed: Home's tab layer shows Payment or Account under
  /// the one bar. The tab already shown: Home moves the sheet to its low
  /// stop, the others do nothing. While a tab shows, Home's map is parked
  /// (one session from leaving Home to coming back).
  void _selectTab(int tab) {
    if (tab == _tab.value) {
      if (tab == HomeTabs.home) {
        _animateHomeSheetTo(SheetOffset.absolute(_sheetMinPixels));
      }
      return;
    }
    // Leaving Home for a tab ends a held glide (Fable, final read).
    _endHold();
    final from = _tab.value;
    _tab.value = tab;
    // A tab change is a screen change (tracking, as a route change was).
    moveraNavigationEpoch.value += 1;
    RestartWatch.touch();
    CrashBreadcrumbs.instance.route(switch (tab) {
      HomeTabs.payment => 'tab_payment',
      HomeTabs.activity => 'tab_activity',
      HomeTabs.account => 'tab_account',
      _ => 'home',
    });
    if (from == HomeTabs.home) {
      final session = _tabSession = Completer<void>();
      unawaited(_withParkedHomeMap<void>(() => session.future));
    } else if (tab == HomeTabs.home) {
      final session = _tabSession;
      _tabSession = null;
      if (session != null && !session.isCompleted) session.complete();
    }
  }

  /// Owner round 3: how far the map rises with the sheet: a third of the
  /// sheet's rise above its low stop, at most a quarter of the map.
  double _mapLift(double mapHeight) {
    if (!_homeSheetController.hasClient) return 0;
    final offset = _homeSheetController.metrics?.offset;
    if (offset == null || !offset.isFinite) return 0;
    return _mapLiftAt(offset, mapHeight);
  }

  /// [_mapLift] with the sheet at [offset].
  double _mapLiftAt(double offset, double mapHeight) {
    final rise = offset - _sheetMinPixels;
    if (_logoFollows && !LogoOverSheet.web) {
      // Point 18: the same third of the way, and near full the sheet's
      // own speed ([SheetMapRule]).
      return math.max(
        -_mapLowExtra,
        SheetMapRule.lift(
          rise,
          room: mapHeight - _sheetMinPixels - 2 * LogoOverSheet.under,
          share: 1 / 3,
        ),
      );
    }
    if (Home.mapFollowsLow) {
      // Owner 2026-12-10: between LOW and MIDDLE the map follows the sheet
      // frame by frame too, the same third of the way (it sits lower at
      // LOW, by [_mapLowExtra]), so nothing moves after a stop.
      return (rise / 3).clamp(-_mapLowExtra, mapHeight / 4);
    }
    if (rise <= 0) return 0;
    return (rise / 3).clamp(0.0, mapHeight / 4);
  }

  /// How much lower the map sits at LOW ([Home.mapFollowsLow]): a third of
  /// the way from MIDDLE down to LOW. The map is that much taller at the
  /// top (and padded there), so moving it down never shows a gap.
  double get _mapLowExtra {
    if (!Home.mapFollowsLow) return 0;
    final low = _sheetLowPixels;
    if (low == null) return 0;
    return math.max(0.0, (_sheetMinPixels - low) / 3);
  }

  /// Owner round 1: the map's height is read once per layout (a new width:
  /// a rotation, a resized window), not per frame. Within one layout it
  /// keeps the tallest height seen, so a viewport that shrinks and grows
  /// again for a moment (a mobile browser's bars during a sheet drag) never
  /// resizes the map, and the map never moves under the rider's finger.
  /// The part below a shorter viewport is simply clipped.
  double _stableMapHeight(Size viewport) {
    final last = _mapLayout;
    if (last == null ||
        last.width != viewport.width ||
        viewport.height > last.height) {
      _mapLayout = viewport;
    }
    return _mapLayout!.height;
  }
}

/// HOME-LOW-STOP-TUCK (Fable PLAN OK 3): the map controls and the camera
/// padding with the LOW stop.
extension _HomeLowStopMap on _HomeState {
  /// LOW's height: the 23 pt gap, the column down to the "Where to?"
  /// bottom (with the promotion row when one shows), and the content end
  /// (bar top + 12). Null until measured.
  double? get _sheetLowPixels {
    final content = _lowContentPx;
    if (content == null) return null;
    final low =
        HomeSheetGap.collapsed +
        content +
        HomeSheetScroll.contentEndFromBottom(
          MediaQuery.paddingOf(context).bottom,
        );
    return low < _sheetMinPixels - 1.5 ? low : null;
  }

  /// The live sheet top between LOW and MIDDLE, held at MIDDLE above it.
  double get _liveLowerPixels {
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    if (offset == null || !offset.isFinite) return _sheetMinPixels;
    return math.min(offset, _sheetMinPixels);
  }

  /// The location notice above the sheet (moved here from home.dart).
  Widget _locationNotice() => _followSheet(
    (bottom) => HomeLocationNotice(
      location: _locationCtl,
      bottom: bottom,
      onRetry: _detectCurrentAddress,
      onPrecise: _turnOnPreciseLocation,
    ),
  );

  /// Owner 2026-12-11: the promotion tab, tucked into the left edge of the
  /// map ([PromoTab]), a little under the menu/places buttons (owner
  /// 2026-12-25); under the sheet, which never moves.
  /// A tap with a promotion opens the "Where to?" search.
  Widget _promoTabLayer() => Positioned.fill(
    child: ListenableBuilder(
      // The promotion, and a ride that starts or ends while Home stays on
      // top (review 2026-12-12: no route change rebuilds the layer then).
      listenable: Listenable.merge([
        AppScope.instance.promotion,
        AppScope.instance.ride.statusListenable,
      ]),
      builder: (context, _) {
        // TestFlight 116 (owner screenshot 2026-12-12): the OFFERS tab stood
        // over the Finding your driver title. Every screen above Home is an
        // opaque route, so Flutter does not paint Home there; on iOS the tab
        // sits above Home's native map, which stays mounted while covered
        // (G25), and its native overlay could stay on screen. Home builds no
        // tab at all while another screen covers it (ModalRoute rebuilds
        // this on every cover/uncover) or a ride is booked, searching,
        // matched or on the trip.
        final status = AppScope.instance.ride.status;
        final rideOn =
            status.index >= RideStatus.bookingRequested.index &&
            status.index <= RideStatus.approachingDropoff.index;
        // Under a popup (the places popup) Home still shows, and so does the
        // tab: only a whole screen over Home stops its tickers.
        final covered =
            !(ModalRoute.of(context)?.isCurrent ?? true) &&
            !TickerMode.valuesOf(context).enabled;
        if (rideOn || covered) {
          return const SizedBox.shrink(key: ValueKey('promo-tab-hidden'));
        }
        return PromoTab(
          promotion: AppScope.instance.promotion.active,
          onOpenSearch: _handleDestinationTap,
          imageOrigin: AppScope.instance.environment.apiBaseUrl,
          // Owner 2026-12-13: dragged up, the tab's top stops level with
          // the menu/places buttons (same top as in home.dart).
          topLimit: ResSize.h * PremiumTopActions.topDesign,
          startMiddle:
              ResSize.h * PremiumTopActions.topDesign +
              PremiumTopActions.visibleHeight +
              PromoTab.underButtons,
        );
      },
    ),
  );

  /// [build] with the live lower sheet top, rebuilt as the sheet moves.
  Widget _followSheet(Widget Function(double bottom) build) => AnimatedBuilder(
    animation: _homeSheetController,
    builder: (_, __) => build(_liveLowerPixels),
  );

  /// Owner decision 2026-12-08: the Google Maps SDK draws its logo in the
  /// bottom-left corner of the PADDED map, so the bottom padding puts it
  /// right on the sheet's top edge at the stop the sheet settled on: the
  /// map's lower edge is at H - lift, the sheet's top at H - stop, so the
  /// bottom padding is stop - lift. The camera sits at the padded centre,
  /// (top padding + box - bottom padding) / 2 from the map's top, so the top
  /// padding takes the SAME change: the camera stays exactly where it was,
  /// the map never moves, only the logo does (owner 2026-12-10). At LOW the
  /// bottom drops by twice [_mapLowExtra], so the map is that much taller at
  /// the top ([_mapTopRoom], a fixed size: the map view is never resized).
  ///
  /// Point 18: the stop is the sheet's live place ([_logoFollows]), so
  /// the logo and the sheet are one part.
  EdgeInsets _homeMapPadding(double mapHeight) =>
      _homeMapFrame(mapHeight).padding;

  /// How much further than [_mapLift] the map goes up now. The padding alone
  /// can take the logo only so high: with the tab at its start (owner
  /// 2026-12-25) not over the open card, while a finger holds the sheet
  /// between MIDDLE and FULL. The map takes it the rest of the way; 0 at
  /// every stop and with the card tucked.
  double _mapMoreLift(double mapHeight) => _homeMapFrame(mapHeight).more;

  /// The map, up with the sheet by [_mapLift] and [_mapMoreLift].
  Widget _risingMap(double mapHeight, Widget map) => AnimatedBuilder(
    animation: _homeSheetController,
    builder: (context, map) => Transform.translate(
      offset: Offset(0, -_mapLift(mapHeight)),
      child: map,
    ),
    child: MapMoreLift(
      follows: _logoMoves,
      more: () => _mapMoreLift(mapHeight),
      child: map,
    ),
  );

  ({EdgeInsets padding, double more}) _homeMapFrame(double mapHeight) {
    final top = _mapTopRoom;
    final bottom = _mapPadBottom;
    final live = _logoFollows && _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    final stop = live ?? _logoStop;
    if (!Home.logoAboveSheet || stop == null || !stop.isFinite) {
      return (padding: EdgeInsets.only(top: top, bottom: bottom), more: 0);
    }
    final beside = _logoBeside(stop, mapHeight);
    // Google's free space under its logo.
    final wanted =
        stop - _mapLiftAt(stop, mapHeight) + LogoOverSheet.under + beside.up;
    // Never a negative padding: both sides move by the same amount.
    if (_logoFollows && LogoOverSheet.web) {
      // The page moves Google's logo itself, at any height.
      return (
        padding: EdgeInsets.fromLTRB(beside.left, top, beside.left, wanted),
        more: 0,
      );
    }
    var shift = (wanted - bottom).clamp(-math.min(top, bottom), mapHeight);
    var more = 0.0;
    if (_logoFollows) {
      // Never an empty padded map, and whole screen pixels: no message to
      // the map for a change nobody can see.
      final most = (mapHeight - bottom - SheetMapRule.minRoom) / 2;
      more = (shift - math.max(0.0, most)).clamp(0.0, beside.up);
      final px = MediaQuery.devicePixelRatioOf(context);
      shift = (math.min(shift, math.max(0.0, most)) * px).roundToDouble() / px;
    }
    return (
      padding: EdgeInsets.fromLTRB(
        beside.left,
        top + shift,
        beside.left,
        bottom + shift,
      ),
      more: more,
    );
  }

  /// The logo's lower edge over the sheet's, as the map draws it here.
  double get _logoGap => LogoOverSheet.under + LogoOverSheet.ownUnder;

  /// How far before the tab the logo starts to give way.
  static const double _logoEaseWay = 56;

  /// How much of the tab may come out of the sheet until the logo is beside
  /// it: less than reaches the logo's own height.
  static const double _logoOutWay = 8;

  /// Down, the sheet's lowest stop.
  double get _sheetDownPixels => _sheetLowPixels ?? _sheetMinPixels;

  /// The logo's upper edge over a sheet of [sheet].
  double _logoTop(double sheet, double mapHeight) =>
      mapHeight - sheet - _logoGap - LogoOverSheet.logoHeight;

  /// Owner 2026-12-23: the logo stands at its own place at the left, the
  /// card tucked, opening or open. Only where the sheet brings it as high as
  /// the tab or card does it give way to the right, eased over the sheet's
  /// own way before it, for nothing of the card may touch Google's logo. The
  /// left room is given on the right too, so the map's centre stays. Phones:
  /// that leaves no width beside the open card, so the logo also goes up and
  /// stands over the card ([up]).
  ({double left, double up}) _logoBeside(double stop, double mapHeight) {
    if (!PromoTab.enabled || !_logoFollows) return (left: 0, up: 0);
    const free = LogoOverSheet.around;
    final card = PromoTab.place.value;
    const tucked = PromoTab.reach + free;
    final wanted = math.max(tucked, card.right + free);
    // How far the logo stands under the card, or over it.
    double below(double sheet) =>
        _logoTop(sheet, mapHeight) - card.bottom - free;
    double above(double sheet) =>
        card.top - free - _logoTop(sheet, mapHeight) - LogoOverSheet.logoHeight;
    double share(double part) => Curves.easeInOut.transform(part.clamp(0, 1));
    // With the sheet down the logo is always at its own place: the way it
    // gives way on begins above that.
    final way = math.min(_logoEaseWay, below(_sheetDownPixels));
    final apart = below(stop);
    final under = apart <= 0
        ? 1.0
        : way <= 0
        ? 0.0
        : 1 - share(apart / way);
    // Pulled up over the card the sheet hides it, and the logo is back at its
    // place. The tab comes out of the sheet with its round corner first, too
    // small there to reach the logo; the open card is as wide at once.
    final out = mapHeight - stop - card.top - PromoTab.cornerDrop;
    final seen = wanted <= tucked
        ? share(out / _logoOutWay)
        : (out > 0 ? 1.0 : 0.0);
    final beside = math.min(under, seen);
    if (beside == 0) return (left: 0, up: 0);
    final most = LogoOverSheet.web
        ? double.infinity
        : math.max(
            tucked,
            (MediaQuery.sizeOf(context).width -
                    LogoOverSheet.ownLeft -
                    LogoOverSheet.logoWidth) /
                2,
          );
    final left = math.min(wanted, most);
    if (LogoOverSheet.web || wanted <= tucked || beside < 1) {
      return (left: left * beside, up: 0);
    }
    // Up there before the card is where the logo can no longer give way. A
    // sheet dragged up under an open card takes the logo over it in one
    // step: there is no free way past the card.
    final gone = most <= tucked ? 1.0 : (left - tucked) / (most - tucked);
    return (
      left: left,
      up:
          math.max(0, -above(stop)) *
          Curves.easeInOut.transform(gone.clamp(0.0, 1.0)),
    );
  }

  /// What moves the logo: the sheet, and the promotion card's own way.
  Listenable get _logoMoves =>
      Listenable.merge([_homeSheetController, PromoTab.place]);

  /// Over the sheet, and in the browser over Google's legal text.
  double _recenterBottom(double sheet) =>
      sheet + ResSize.h * 14 + LogoOverSheet.legalRoom;

  /// Point 18: the logo goes with the sheet in every frame.
  bool get _logoFollows =>
      LogoOverSheet.enabled &&
      Home.logoFollowsSheet &&
      Home.logoAboveSheet &&
      Home.mapFollowsLow;

  /// The padding of this very frame for the map layer; null: only the
  /// padding of the last settle.
  EdgeInsets Function()? _livePadding(double mapHeight) =>
      _logoFollows ? () => _homeMapPadding(mapHeight) : null;

  /// The camera sums keep MIDDLE's room in every frame of a slide.
  EdgeInsets _framePadding(double mapHeight) => _logoFollows
      ? EdgeInsets.only(top: _mapTopRoom, bottom: _mapPadBottom)
      : _homeMapPadding(mapHeight);

  /// The map's extra height above the screen top: [_mapLowExtra] (it sits
  /// that much lower at LOW), and as much again for the logo's padding; a
  /// little more for a sheet pulled under LOW ([_pullRoom]).
  double get _mapTopRoom => Home.logoAboveSheet
      ? 2 * _mapLowExtra + (_logoFollows && !LogoOverSheet.web ? _pullRoom : 0)
      : _mapLowExtra;

  /// The sheet gives way about this much when it is pulled under LOW.
  static const double _pullRoom = 20;

  /// The camera padding: the stop the sheet last settled on (never during a
  /// drag; owner 2026-12-03, no map jump), at most MIDDLE.
  double get _mapPadBottom => Home.mapFollowsLow
      // Owner 2026-12-10: the camera keeps MIDDLE's padding at every stop;
      // the map itself follows the sheet ([_mapLift]), so the camera never
      // moves after a stop.
      ? _sheetMinPixels
      : math.min(_mapPadStop ?? _sheetMinPixels, _sheetMinPixels);
}
