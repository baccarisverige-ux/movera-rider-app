part of 'select_ride.dart';

extension _SelectRideSheetControl on _SelectRideState {
  /// Whether [ride] has a price in this pickup's currency yet (a list price
  /// in kronor is never shown for a pickup priced in euros or dinars).
  bool _hasPrice(_RideOption ride) => _selection.hasPriceFor(
    ride.id,
    catalogCurrency: ride.currency,
    catalogPrice: ride.price,
  );

  List<_RideOption> get _visibleRides {
    final rides = _allRides;
    return [
      for (final ride in rides)
        if (!_SelectRideState._premiumGroup.contains(ride.id)) ride,
      for (final ride in rides)
        if (_SelectRideState._premiumGroup.contains(ride.id)) ride,
    ];
  }

  TextStyle _text(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = _SelectRideState._ink,
    double? height,
    double? letterSpacing,
  }) {
    return moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  String _compactAddress(String value) {
    final cleaned = value.trim();
    if (cleaned.isEmpty) return context.l10n.unknownPlace;
    return shortenPlace(cleaned);
  }

  /// [value] in this pickup's currency, exact (price format, owner
  /// 2026-11-14: the same number as the receipt).
  String _kr(double value) => formatMoney(_selection.moneyOf(value));

  /// UI-10: a price never takes more than 30% of the screen width; at large
  /// text it shrinks to fit instead of pushing the ride row off screen.
  Widget _fitPrice(BuildContext context, Widget price) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * 0.3,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: price,
    ),
  );

  // RIDER-CHOOSE-RIDE-V38: 131 (was 134), the v38 footer's height.
  // Fable risk: never less than the footer as measured (large text).
  // Exact-v2 mockup: 142 (line 1, 7, pay row 63, 10, button 55, 6) + the
  // safe area (176 on a 402 x 874 iPhone).
  double _footerHeight(MediaQueryData media) =>
      math.max(143 + media.padding.bottom, _footerMeasured ?? 0);

  // Owner v38 (IMG_9651): the 22 pt handle row only (its 44 pt touch area overlaps); "Try again" (R1) sits in
  // the handle row at the right, so the sheet never changes height for it
  // or for the promo (Fable C).
  // Exact-v2 mockup: + the "Choose a ride" title block (its line 60 under
  // the sheet's top).
  double _headerHeight() => _handleRow + _v38TitleBlock;

  /// Low stop: only the chosen ride above the payment block.
  double _minSheet(MediaQueryData media) =>
      (_headerHeight() +
              // RIDER-CHOOSE-RIDE-V38 (owner mockup compare-low-card-nobadge):
              // the list's top padding (2), the LOW card and a 12 pt gap
              // above the footer. Fable F: the card as measured (a debt or
              // fee line, large text), until then the plain card (the old
              // row + 2 lines, padding 16/10: 78 + 17).
              // Exact-v2 mockup: the list's 18 pt top and the LOW card (86,
              // no description). Owner (sheet_close_pins_selected_on_pay_line,
              // after TestFlight 92): the card's frame sits ON the pay row,
              // no gap and no line: it ends 7 under the footer's top, where
              // the pay card starts.
              _v38ListTop +
              // New rider design (07-category.png): the card's frame stands
              // on the footer's top.
              (_lowCardHeight ?? _v38RowPitch) +
              _footerHeight(media))
          // Fable risk (320x568, text 2.0): the LOW card stays whole; the
          // map keeps a strip above it.
          // Large text (x 1.6 and up, owner's badge line on the LOW card):
          // the map strip shrinks to 100 so the card stays whole.
          .clamp(
            232.0,
            math.max(
              232.0,
              media.size.height -
                  media.padding.top -
                  (media.textScaler.scale(1) >= 1.6 ? 100 : 140),
            ),
          );

  Future<void> _mountMapWhenRouteSettles() async {
    final navigationBarrierWatch = Stopwatch()..start();
    await waitForCurrentRouteToSettle(context);
    navigationBarrierWatch.stop();
    RouteTransitionMetrics.navigationBarrier(navigationBarrierWatch.elapsed);
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() => _mapReady = true);
  }

  double _maxSheet(MediaQueryData media) {
    final whole = _maxSheetOfScreen(media);
    final list = _shortListHeight(media, full: true);
    final ends = list == null ? whole : math.min(whole, list);
    return math.max(ends, _minSheet(media) + 1);
  }

  /// Owner 2026-12-23: never an empty space between the end of the list and
  /// the payment part. A list shorter than the sheet: the sheet ends where the
  /// list ends. This is that height, at full or at the middle stop; null: not
  /// measured yet.
  double? _shortListHeight(MediaQueryData media, {required bool full}) {
    final list = _r5.listEnd;
    if (list == null) return null;
    return _handleRow +
        (full ? _r5.chips : 0) +
        _v38ListTop +
        (full ? list.full : list.middle) +
        _footerHeight(media);
  }

  bool _listIsShort(MediaQueryData media) {
    final list = _shortListHeight(media, full: true);
    return list != null && list < _maxSheetOfScreen(media);
  }

  /// Reads where the list ends, from its rows as they are laid out. Another
  /// car chosen in the same list may only make it longer, so a tap never lets
  /// the sheet go down.
  void _measureListEnd() {
    final scroll = _r5.scroll;
    final media = _media;
    final low = _lowCardHeight;
    if (media == null || scroll == null || !scroll.hasClients) return;
    if (low == null || _r5.fullCard <= 0) return;
    final rows = _pushRows(scroll.positions.last);
    final id = _selection.selectedRideId;
    final chosen = _r5.swapItems.indexOf(id);
    if (chosen < 0 || rows == null || rows.length < _r5.swapItems.length) {
      return;
    }
    final list =
        '${_r5.swapItems.join('|')}|${media.size.width}|'
        '${media.textScaler.scale(1)}';
    final others = rows.last.at + rows.last.height - rows[chosen].height;
    // The other rows are lower at the middle stop, without their words.
    final shut = _noteRoomOf(media) * (_rideCount() - 1);
    final full = others + shut * (1 - _r5.laidGrow) + _r5.fullCard;
    final middle = others - shut * _r5.laidGrow + low;
    final before = _r5.listEnd;
    final sameList = before != null && before.list == list;
    double kept(double old, double read, double now) => !sameList
        ? now
        : before.chosen == id
        ? old + now - read
        // Less than a point (another card's rounding) does not move the sheet.
        : now - old < 1
        ? old
        : now;
    final next = (
      list: list,
      chosen: id,
      readFull: full,
      readMiddle: middle,
      full: kept(before?.full ?? 0, before?.readFull ?? 0, full),
      middle: kept(before?.middle ?? 0, before?.readMiddle ?? 0, middle),
    );
    final short = _listIsShort(media);
    _r5.listEnd = next;
    if (sameList &&
        (next.full - before.full).abs() < 0.5 &&
        (next.middle - before.middle).abs() < 0.5) {
      return;
    }
    if (short || _listIsShort(media)) _onLowStopPart(() {});
  }

  double _maxSheetOfScreen(MediaQueryData media) {
    final full = math.max(
      selectRideMaxSheetHeight(media),
      // Never over the safe area's top (large text on a small phone).
      math.min(_minSheet(media) + 120, media.size.height - media.padding.top),
    );
    if (_promoBandPercent == null) return full;
    // Plan job 10: the promotion row above the sheet stays on the screen,
    // just under the clock (also on a short screen with large text).
    return math.min(
      full,
      media.size.height -
          media.padding.top -
          // As [selectRideMaxSheetHeight]: large text takes the whole height.
          (media.textScaler.scale(1) >= 1.6 ? 0 : selectRideFullTopGap) -
          _SelectRideState._promoFullDrop,
    );
  }

  /// Middle stop: about three short rows.
  double _midSheet(MediaQueryData media) {
    final kept = _r5.middle;
    if (kept != null && kept.key == _middleKey(media)) {
      return kept.height.clamp(_minSheet(media), _maxSheet(media));
    }
    return _midSheetNow(media);
  }

  /// Owner 2026-12-23: a tap on a category never moves the sheet. The middle
  /// stop is counted from the low one, which changes with the chosen car (a
  /// line more in the later ride's rule text): the sheet that rests there
  /// keeps its height, until it has been at another stop.
  void _keepMiddle() {
    final media = _media;
    if (media == null || !_sheetController.isAttached) return;
    final px = _sheetController.pixels;
    if ((px - _midSheet(media)).abs() > 1) return;
    _r5.middle = (key: _middleKey(media), height: px);
  }

  Object _middleKey(MediaQueryData media) => (
    media.size,
    media.padding,
    media.textScaler.scale(1),
    _scheduledPickup != null,
    _promoBandPercent != null,
  );

  double _midSheetNow(MediaQueryData media) {
    final whole = _midSheetOfScreen(media);
    final list = _shortListHeight(media, full: false);
    return list == null
        ? whole
        : math.max(_minSheet(media) + 1, math.min(whole, list));
  }

  double _midSheetOfScreen(MediaQueryData media) => math.min(
    // Plan job 10: with the promotion's lower full stop the middle stays
    // between the two on a short screen with large text.
    // Exact-v2 mockup: two more rows with their descriptions (+205: the
    // sheet's top at 312 on 402 x 874).
    // final-set-v2.png: MIDDLE is 227 above LOW (sheet top 310 on 402 x
    // 874).
    // New rider design (08-category-middle.png): 189 above a low card with a
    // badge (sheet top 360 on 402 x 874), the same place without one.
    _minSheet(media) + 189 + (_chosenHasBadge ? 0 : _v38BadgeRoom),
    math.max(
      _maxSheet(media) - (_promoBandPercent == null ? 60 : 40),
      (_minSheet(media) + _maxSheet(media)) / 2,
    ),
  );

  double _midValue(MediaQueryData media) {
    final range = _maxSheet(media) - _minSheet(media);
    if (range <= 0) return 1;
    return ((_midSheet(media) - _minSheet(media)) / range).clamp(0.0, 1.0);
  }

  /// The sheet's height as a fraction of the screen, which is how the
  /// draggable sheet measures its stops.
  double _fractionOf(double pixels, MediaQueryData media) =>
      (pixels / media.size.height).clamp(0.0, 1.0);

  void _snapSheetTo(double target, {double velocity = 0}) {
    final media = _media;
    if (media == null || !_sheetController.isAttached) return;
    _fitSlideTarget = target;
    _snapStartedAtLift = true;
    _slideFitStarted = true;
    unawaited(_fitRoute());
    final minSheet = _minSheet(media);
    final pixels = minSheet + (_maxSheet(media) - minSheet) * target;
    // Reduce motion: the sheet is there at once (0 ms).
    if (MoveraMotion.reduced(context)) {
      _sheetController.jumpTo(_fractionOf(pixels, media));
      return;
    }
    // An animation shows its start for one whole frame: the sheet would
    // stand still at the lift. Half a frame of the finger's way first.
    final lead = velocity * 0.008;
    final left = pixels - _sheetController.pixels;
    if (lead * left > 0 && lead.abs() < left.abs() / 2) {
      _sheetController.jumpTo(
        _fractionOf(_sheetController.pixels + lead, media),
      );
    }
    final run = ++_r5.runs;
    _r5.running = true;
    final distance = pixels - _sheetController.pixels;
    final rate = SheetSpringCurve.rateFor(
      rate: selectRideSnapRate,
      distance: distance,
      velocity: velocity,
    );
    // A faster spring is there sooner, by the same measure.
    final length = selectRideSnapDuration * (selectRideSnapRate / rate);
    unawaited(
      _sheetController
          .animateTo(
            _fractionOf(pixels, media),
            duration: MoveraMotion.of(context, length),
            curve: SheetSpringCurve(
              distance: distance,
              velocity: velocity,
              rate: rate,
              length: length,
            ),
          )
          .whenComplete(() {
            if (run == _r5.runs) _r5.running = false;
          }),
    );
  }

  /// The fixed header is outside the list, so its drags move the sheet by
  /// hand and settle on the nearest stop (a fling moves one stop).
  void _onHeaderDragUpdate(DragUpdateDetails details, MediaQueryData media) {
    if (!_sheetController.isAttached) return;
    _sheetDragging = true;
    if (!_headerDragging) _headerDragFrom = _sheetSlide.value;
    _headerDragging = true;
    final pixels = (_sheetController.pixels - details.primaryDelta!).clamp(
      _minSheet(media),
      _maxSheet(media),
    );
    _sheetController.jumpTo(_fractionOf(pixels, media));
  }

  void _onHeaderDragEnd(DragEndDetails details, MediaQueryData media) {
    _sheetDragging = false;
    _headerDragging = false;
    _r5.push.lifted = _frameTime;
    final velocity = details.primaryVelocity ?? 0;
    final current = _sheetSlide.value;
    final from = _headerDragFrom ?? current;
    _headerDragFrom = null;
    final stops = <double>[0, _midValue(media), 1];
    double target;
    // A fling goes to the first stop beyond where the drag started, in the
    // flick's direction, that is not behind the finger. A stop the finger
    // passed by less than 48 pt still counts as ahead (320x568: a fling
    // down from FULL that just crossed MIDDLE skipped to LOW).
    final range = _maxSheet(media) - _minSheet(media);
    final slack = range > 0 ? 48 / range : 0.05;
    if (velocity < -480) {
      target = stops.firstWhere(
        (s) => s > from + 0.01 && s >= current - slack,
        orElse: () => 1,
      );
    } else if (velocity > 480) {
      target = stops.lastWhere(
        (s) => s < from - 0.01 && s <= current + slack,
        orElse: () => 0,
      );
    } else {
      target = stops.reduce(
        (a, b) => (a - current).abs() <= (b - current).abs() ? a : b,
      );
    }
    _snapSheetTo(target, velocity: -velocity);
  }

  void _toggleSheet(MediaQueryData media) {
    _snapSheetTo(_sheetSlide.value > 0.98 ? _midValue(media) : 1);
  }

  /// A tick when the sheet lands on a new stop. Rider job 3 (Fable 2c):
  /// the camera already left for the stop guessed at the lift; when the
  /// sheet rests elsewhere, one correcting move at the sheet's speed (an
  /// unchanged framing is skipped by its key).
  bool _onSheetScroll(ScrollNotification n, MediaQueryData media) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _sheetDragging = true;
    }
    if (n is! ScrollEndNotification) return false;
    // A header drag moves the sheet by hand (jumpTo ends a scroll on every
    // tick): it is still a finger on the sheet until it lifts.
    if (_sheetDragging && !_headerDragging) {
      _sheetDragging = false;
      _syncSheetOverlay();
    }
    if (_sheetFingerDown) return false;
    final v = _sheetSlide.value;
    final nearest = _nearestStop(v, media);
    if ((nearest - v).abs() > 0.02) return false;
    if (nearest == _settledStop &&
        _guessedStop == null &&
        _fitSlideTarget == null) {
      return false;
    }
    if (nearest != _settledStop) {
      HapticFeedback.selectionClick();
      // V38: a drag that ends right on a stop (pushed onto LOW) has no snap
      // left to aim the camera: frame the stop it rests on.
      _fitSlideTarget ??= nearest;
    }
    _restedOn(nearest);
    return false;
  }

  /// The sheet rests on [stop]: the framing of that stop at the sheet's
  /// speed (the same framing as the one flown at the lift is skipped), then
  /// later fits (a road line that loads) get the normal flight again.
  void _restedOn(double stop) {
    _sheetRest?.cancel();
    _sheetRest = null;
    _guessedStop = null;
    final moved = _settledStop != stop;
    _settledStop = stop;
    if (moved) _r5RestedOn(stop);
    if (_fitSlideTarget == null) return;
    _fitSlideTarget = stop;
    _slideFitStarted = true;
    unawaited(_fitRoute());
    // A fit queued behind the running flight still needs the stop; once
    // nothing flies, later fits (a road line) get the normal flight.
    unawaited(
      _fits.whenIdle().then((_) {
        if (_fitSlideTarget == stop && !_sheetFingerDown) {
          _fitSlideTarget = null;
        }
      }),
    );
  }

  double _nearestStop(double v, MediaQueryData media) {
    final stops = <double>[0, _midValue(media), 1];
    return stops.reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);
  }

  /// Rider job 3 (Fable 2c): a finger on the sheet. A slide fit still
  /// flying stops under it (the map's own touch rule, [MapView.interrupt]).
  void _onSheetPointerDown(PointerDownEvent event) {
    _r5.lift = ScrollConfiguration.of(context).velocityTrackerBuilder(context)(
      event,
    )..addPosition(event.timeStamp, event.position);
    _sheetFingerDown = true;
    _r5.caught = false;
    if (_r5.running && _sheetController.isAttached) {
      // Plan job 11: a finger laid on a sheet that runs stops it, and the map
      // with it, also a finger that does not move.
      _r5.runs++;
      _r5.running = false;
      _r5.caught = true;
      _sheetController.jumpTo(_sheetController.size);
    }
    _snapStartedAtLift = false;
    final slideFit = _slideFitStarted;
    _slideFitStarted = false;
    _liftExtent = null;
    _guessedStop = null;
    final map = AppScope.instance.maps.controller;
    if (!slideFit || map == null || !selectRideMayMoveMap()) {
      return;
    }
    final view = mapViewOf(map);
    if (!view.easing) return;
    view.interrupt();
    _fits.forgetFraming();
    _cameraStoppedByFinger = true;
  }

  /// The finger lifted: the next extent change says where the sheet goes.
  void _onSheetPointerUp(PointerEvent event) {
    final speed = event is PointerUpEvent ? _liftSpeed() : 0.0;
    // Plan job 11: the list's own snap has no spring. It starts in this very
    // event; right after it the screen's move takes over, to the same stop.
    if (_sheetDragging && !_headerDragging) {
      scheduleMicrotask(() => _springAfterListDrag(speed));
    } else if (_r5.caught && !_headerDragging) {
      // Caught and let go without a move: on to the nearest stop, unless the
      // same finger asked for one (a tap on the grab line).
      scheduleMicrotask(() {
        final media = _media;
        if (!mounted || media == null || !_sheetController.isAttached) return;
        if (_r5.running || _sheetFingerDown) return;
        final nearest = _nearestStop(_sheetSlide.value, media);
        if ((nearest - _sheetSlide.value).abs() > 0.001) _snapSheetTo(nearest);
      });
    }
    _r5.caught = false;
    _sheetFingerDown = false;
    _r5.push.lifted = _frameTime;
    _liftExtent = _sheetController.isAttached ? _sheetController.size : null;
    if (!_cameraStoppedByFinger) return;
    _cameraStoppedByFinger = false;
    // A sheet that does not move after the lift: the camera finishes the
    // framing of the stop it is on.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _liftExtent == null) return;
      final media = _media;
      if (media == null) return;
      _fitSlideTarget = _nearestStop(_sheetSlide.value, media);
      unawaited(_fitRoute());
      _fitSlideTarget = null;
    });
  }

  /// The finger's speed at the lift (up: positive), by the same rules as
  /// Flutter's own drag: the platform's tracker, slow or short is none.
  double _liftSpeed() {
    final tracker = _r5.lift;
    final scroll = _r5.scroll;
    if (tracker == null || scroll == null || !scroll.hasClients) return 0;
    final physics = scroll.positions.last.physics;
    final estimate = tracker.getVelocityEstimate();
    if (estimate == null) return 0;
    final speed = estimate.pixelsPerSecond.dy;
    if (speed.abs() <= physics.minFlingVelocity ||
        estimate.offset.dy.abs() <= physics.minFlingDistance) {
      return 0;
    }
    return -speed.clamp(-physics.maxFlingVelocity, physics.maxFlingVelocity);
  }

  /// The stop Flutter's snap chooses after a list drag, reached by the
  /// spring. Nothing where Flutter would not snap (a stop, the list's own
  /// scroll).
  void _springAfterListDrag(double speed) {
    final media = _media;
    final scroll = _r5.scroll;
    if (!mounted || media == null || scroll == null) return;
    if (!_sheetController.isAttached || !scroll.hasClients) return;
    if (_sheetFingerDown || _headerDragging) return;
    final position = scroll.positions.last;
    if (speed < 0 && position.pixels > 0) return;
    final at = _sheetController.pixels;
    final values = <double>[0, _midValue(media), 1];
    final low = _minSheet(media);
    final range = _maxSheet(media) - low;
    final stops = [for (final v in values) low + range * v];
    if (stops.any((s) => (s - at).abs() < 0.5)) return;
    final next = stops.indexWhere((s) => s >= at);
    if (next <= 0) return;
    final slow = _snapTolerance(position);
    final int to;
    if (speed.abs() <= slow) {
      to = at - stops[next - 1] < stops[next] - at ? next - 1 : next;
    } else {
      to = speed < 0 ? next - 1 : next;
    }
    _sheetDragging = false;
    _snapSheetTo(values[to], velocity: speed);
  }

  /// Under this speed Flutter's snap takes the nearest stop.
  static double _snapTolerance(ScrollPosition position) =>
      position.physics.toleranceFor(position).velocity;

  /// Rider job 3 (Fable 2c): the first move of the sheet after the lift
  /// (its own snap after a list drag): the camera leaves now for the next
  /// stop in that direction, at the sheet's speed. A snap the screen made
  /// itself ([_snapSheetTo]) already chose its stop.
  bool _onSheetExtent(DraggableScrollableNotification n, MediaQueryData media) {
    // CHOOSE-RIDE-REDESIGN R-5: however the sheet reaches the low stop, the
    // hidden list goes back to its top (opening shows the first ride).
    // (Owner's reference: no list-to-top at LOW; the list scrolled with
    // the sheet.)
    if ((_guessedStop != null || _fitSlideTarget != null) &&
        !_sheetFingerDown) {
      // A move the list's own snap did not finish (another snap took the
      // sheet elsewhere ends without a ScrollEnd): the rest is the first
      // frame without a move.
      _sheetRest?.cancel();
      _sheetRest = Timer(const Duration(milliseconds: 50), () {
        _sheetRest = null;
        if (!mounted || _sheetFingerDown) return;
        final v = _sheetSlide.value;
        final nearest = _nearestStop(v, media);
        if ((nearest - v).abs() > 0.02) return;
        _restedOn(nearest);
      });
    }
    final lift = _liftExtent;
    if (_sheetFingerDown || lift == null) return false;
    if ((n.extent - lift).abs() < 0.0005) return false;
    _liftExtent = null;
    if (_fitSlideTarget != null && _snapStartedAtLift) return false;
    final current = _sheetSlide.value;
    final up = n.extent > lift;
    final stops = <double>[0, _midValue(media), 1];
    final target = up
        ? stops.firstWhere((s) => s > current + 0.01, orElse: () => 1)
        : stops.lastWhere((s) => s < current - 0.01, orElse: () => 0);
    _guessedStop = target;
    _fitSlideTarget = target;
    _slideFitStarted = true;
    unawaited(_fitRoute());
    return false;
  }

  /// v0.18.163 (contract.json#liveTraffic.rider): the server's trip time of
  /// [rideId]'s quote (else the selected ride's, else any quote of this
  /// route: they share one route); the straight-line minutes only when no
  /// quote carries one (an older server).
  // Review round 3: the server's trip time only (null: none yet; never the
  // x1.35 @ 40 km/h client guess).
  int? _tripMinutes([String? rideId]) {
    final quotes = _selection.authoritativeQuotes;
    final id = rideId ?? _selectedRideOrNull?.id;
    return (id == null ? null : quotes[id]?.tripMinutes) ??
        quotes.values.map((q) => q.tripMinutes).whereType<int>().firstOrNull;
  }

  /// route-eta-2026-12-01 (owner: no hard-coded "N min"; Fable review):
  /// the server's pickup time of [ride]'s quote (nearest available driver);
  /// null (none online, or no quote yet): no "N min" is shown at all.
  int? _pickupMinutes(_RideOption ride) =>
      _selection.authoritativeQuotes[ride.id]?.pickupMinutes;

  /// route-eta-2026-12-01: the server's trip time only (null: none yet).
  int? _serverTripMinutes(String rideId) {
    final quotes = _selection.authoritativeQuotes;
    return quotes[rideId]?.tripMinutes ??
        quotes.values.map((q) => q.tripMinutes).whereType<int>().firstOrNull;
  }

  /// The chosen pickup time of a scheduled ride, or null for "now".
  DateTime? get _scheduledPickup =>
      _selection.isScheduled ? _selection.scheduledFor : null;

  /// "Arrive 23:48" for [ride]: driver to pickup, then the trip. A scheduled
  /// ride is picked up at its chosen time, so only the trip counts.
  /// route-eta-2026-12-01 (Fable review): only from the server's numbers;
  /// null when one of them is missing (nothing is shown then).
  String? _arrivalFor(_RideOption ride, {int? pickupMinutes}) {
    final trip = _serverTripMinutes(ride.id);
    if (trip == null) return null;
    final scheduled = _scheduledPickup;
    if (scheduled != null) {
      // rider-r5-9: the trip's real time in the pickup zone (as the date
      // picker estimates it), so it holds across a clock change.
      return clockTime(
        ZoneClock.wallAfter(
          _pickupSchedule.timeZone,
          scheduled,
          Duration(minutes: trip),
        ),
      );
    }
    // v0.18.204: with a live pickup ETA, the shown minute's reading, so the
    // clock and the minutes change in the same frame.
    final pickup = pickupMinutes ?? _pickupMinutes(ride);
    if (pickup == null) return null;
    // TestFlight 92: the server's clock, as the quote's freshness reads it
    // (the device clock when no offset is known).
    return clockTime(ServerClock.now().add(Duration(minutes: pickup + trip)));
  }

  /// Row line under the ride name: "23:48 · 8 min" now, or
  /// "Pickup 06:55 · Arrive 07:15" for a scheduled ride; parts the server
  /// has not given are left out (never a made-up time).
  String _timesFor(_RideOption ride) {
    final scheduled = _scheduledPickup;
    final arrival = _arrivalFor(ride);
    if (scheduled != null) {
      return arrival == null
          ? clockTime(scheduled)
          : context.l10n.pickupAtArriveAt(clockTime(scheduled), arrival);
    }
    // Owner round 2, like the other ride apps: "07:14 · 8 min" (when you
    // arrive · how far the car is).
    final pickup = _pickupMinutes(ride);
    if (arrival == null || pickup == null) return '';
    return context.l10n.arriveEtaMin(arrival, '$pickup');
  }

  /// v0.18.200 (contract.json#busyCategory; owner 2026-12-03 "Busy but
  /// still can book"): [ride] has no free driver right now (live ride only,
  /// the zone's busyLabel on). Never for a ride booked for later, an
  /// `unknown` or an older server (no availability).
  bool _busyFor(_RideOption ride) {
    if (_scheduledPickup != null) return false;
    if (!(_zoneConfig?.busyLabel.on ?? true)) return false;
    return _selection.authoritativeQuotes[ride.id]?.isBusy ?? false;
  }

  /// The small grey "Upptagen" / "Busy" pill (V1 mockup): no fade, no tap of
  /// its own (the row's tap selects as always), no popup.
  // Kept (Rule 21): v38 shows a turning circle instead (BUSY-SPINNER B).
  // ignore: unused_element
  Widget _busyPill(_RideOption ride) {
    final label =
        _zoneConfig?.busyLabel.textIn(
          Localizations.localeOf(context).languageCode,
        ) ??
        context.l10n.busyCategoryPill;
    return Container(
      key: ValueKey('busy-pill-${ride.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFEDEFF1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _text(
          12.5,
          color: _SelectRideState._muted,
          weight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Frames the route above the sheet. [force] flies an unchanged framing
  /// too (a newly created map starts from its own camera).
  Future<void> _fitRoute({bool force = false}) {
    // Plan job 11: a move of the sheet needs no flight, the camera goes with
    // it in every frame.
    // Once it goes with the sheet, a new framing is a glide too.
    if (!force &&
        (_fitSlideTarget != null || _r5.frames != null) &&
        _mapGoesWithSheet) {
      _mapFollowsTheSheet();
      return Future<void>.value();
    }
    _r5.camera.release();
    return _fits.fit(force: force);
  }

  /// rider-74: the wallet alone cannot pay a fare above its balance. Says
  /// so and returns true when the wallet is the chosen method for it.
  bool _walletCannotPay(double priceKr) {
    if (_selection.selectedPaymentItem()?.brand != 'wallet' ||
        _selection.walletCovers(priceKr)) {
      return false;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.walletTooLowChooseAnother)),
    );
    return true;
  }

  /// Phase 114/136: a return ride arrives with a prefilled pickup
  /// (origin + 3 h) that nobody validated. Before it can be booked it must
  /// satisfy the same [StockholmSchedule] rules the scheduling picker
  /// enforces (30-minute lead, 5-minute slots) — lead time alone isn't
  /// enough, since a prefill can be legal but still off-grid (e.g. 21:07).
  /// The main Schedule flow already picked its time in that picker, so it is
  /// not re-checked here.
  bool get _returnTimeNeedsPicker {
    if (widget.parentReservationId == null) return false;
    final when = _selection.scheduledFor;
    return when != null &&
        (!_pickupSchedule.isLegalPickup(when) ||
            !StockholmSchedule.isOnGrid(when) ||
            // rider-r4-10: nor past the zone's reservation horizon.
            ZoneClock.wall(when).isAfter(
              _pickupSchedule.latestPickup(_pickupSchedule.horizonDays),
            ));
  }

  /// Q9: Book later times are the pickup zone's wall-clock time.
  PickupSchedule get _pickupSchedule => PickupSchedule.at(
    _pickupPosition.latitude,
    _pickupPosition.longitude,
    config: _zoneConfig,
  );

  /// CHOOSE-RIDE-REDESIGN R-5: this screen's sheet and map state that
  /// select_ride.dart does not hold.
  _SelectRideR5 get _r5 => _selectRideR5[this] ??= _SelectRideR5();

  /// Pins carry the chosen ride's times; rebuilt when the choice changes.
  /// CHOOSE-RIDE-REDESIGN R-5: the time is the selected row's own
  /// ([_rowTimeFor]); a row with no time gives pins with the label only
  /// (owner rule), and so does the sheet at its low stop (the top bar
  /// keeps the time).
  void _syncTimePins() {
    final ride = _selectedRideOrNull;
    final r5 = _r5;
    if (ride == null) {
      r5.labels = null;
      return;
    }
    final before = r5.selectedId;
    r5.selectedId = ride.id;
    // Owner 2026-12-23 (decision 199): a tap moves nothing, also for a car
    // half under the payment part. Only for a screen reader the chosen car
    // still comes into view.
    if (before != null &&
        before != ride.id &&
        MediaQuery.accessibleNavigationOf(context)) {
      unawaited(_scrollSelectedIntoViewSoon());
    }
    final time = _rowTimeFor(ride);
    final scheduled = _scheduledPickup;
    final scheduledClock = time.scheduled != null && scheduled != null
        ? clockTime(scheduled)
        : null;
    final labels = selectRideRouteLabels(
      context.l10n,
      minutes: time.minutes,
      scheduledClock: scheduledClock,
      arrival: time.minutes != null
          ? time.arrival
          : scheduledClock != null
          ? _arrivalFor(ride)
          : null,
      tripMinutes: _serverTripMinutes(ride.id),
      sheetDown: _settledStop == 0,
    );
    r5.labels = labels;
    final pickupCardTime =
        scheduledClock ??
        (time.minutes == null ? null : context.l10n.durMin('${time.minutes}'));
    final dropoffCardTime = time.minutes != null
        ? time.arrival
        : scheduledClock != null
        ? _arrivalFor(ride)
        : null;
    final key = '${ride.id}|$labels|$pickupCardTime|$dropoffCardTime';
    if (key == _timePinKey) return;
    _timePinKey = key;
    unawaited(() async {
      final pins = await Future.wait([
        // Owner (approved mockups): white cards, a small grey "Pickup" /
        // "Drop-off" over the time ("6 min" / "12:33"); the label alone
        // when the row has no time.
        RouteTimeCard.create(
          pickup: true,
          title: context.l10n.topBarPickup,
          time: labels.pickupPinIsWord ? null : pickupCardTime,
        ),
        RouteTimeCard.create(
          pickup: false,
          title: context.l10n.topBarDropoff,
          time: labels.dropoffPinIsWord ? null : dropoffCardTime,
        ),
      ]);
      if (!mounted || key != _timePinKey) return;
      // ignore: invalid_use_of_protected_member
      setState(() {
        _pickupTimePin = pins.first;
        _destinationTimePin = pins.last;
      });
    }());
  }

  /// CHOOSE-RIDE-REDESIGN R-5: the sheet rests on [stop]. The pins follow
  /// (words at the low stop), and below the full stop the list is back at
  /// its top, so opening again starts with the first ride; at the low stop
  /// the chosen ride sits on the pay line.
  void _r5RestedOn(double stop) {
    // New labels rebuild the screen with their pins (no rebuild otherwise).
    _syncTimePins();
    // Owner's reference: the list keeps the scroll the sheet gave it.
  }

  /// Owner (final, after the reference videos): the sheet's stops, snap
  /// and speed are unchanged, and so is the list's scroll. Below HIGH, if
  /// the chosen row is not fully shown above the pay row, it takes the
  /// place of the first row seen from the bottom (kept above the pay row),
  /// and the rows from there down to its own place move down one place:
  /// they swap, animated. As the sheet goes lower it keeps swapping with
  /// the next row up; at LOW it is the one row shown, on the pay card.
  /// Opening swaps them back; at HIGH every row is in its own place.
  ///
  /// Owner 2026-12-23: the push took the swap's place ([_pushSelected]); since
  /// 2026-12-25 (no card changes its size or its distance) with reduce motion
  /// too: the push only follows the finger.
  void _r5GlideSelected() {
    _measureListEnd();
    _pushSelected();
  }

  // Kept (Rule 21): the push took its place.
  // ignore: unused_element
  void _r5SwapSelected({bool again = false}) {
    final media = _media;
    final scroll = _r5.scroll;
    if (media == null || scroll == null || !scroll.hasClients) return;
    if (!_sheetController.isAttached) return;
    var next = const <int, double>{};
    int? took;
    var room = 0.0;
    final id = _selection.selectedRideId;
    final chosen = _r5.swapItems.indexOf(id);
    final atHigh = _sheetController.pixels >= _maxSheet(media) - 0.5;
    final atLow = _sheetController.pixels <= _minSheet(media) + 0.5;
    final viewport = scroll.positions.last.context.notificationContext;
    final position = scroll.positions.last;
    if (atLow && position.pixels > position.minScrollExtent + 0.5) {
      // At LOW the list is at its top (R-5: only the chosen row shows, so
      // nothing seen jumps; opening shows the list from its top). Between
      // HIGH and MIDDLE the list keeps its scroll (no jump under the
      // finger) and the chosen row swaps as needed.
      position.jumpTo(position.minScrollExtent);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _r5SwapSelected();
      });
      return;
    }
    if (!atHigh && chosen >= 0 && viewport != null) {
      Rect? place(int item) {
        final box = _findKeyed(
          viewport,
          ValueKey('select-ride-slot-${_r5.swapItems[item] ?? 'h$item'}'),
        )?.findRenderObject();
        if (box is! RenderBox || !box.attached || !box.hasSize) return null;
        return box.localToGlobal(Offset.zero) & box.size;
      }

      final mid = _midValue(media);
      final reveal = mid <= 0 ? 1.0 : (_sheetSlide.value / mid).clamp(0.0, 1.0);
      final payLine = media.size.height - _footerHeight(media);
      // Fully shown: above the pay row (at LOW, on the pay card).
      // Plan job 10: with the promotion row the same LOW stop has 8 pt more
      // room (no grab line); the card sits that much over the pay row, as
      // on the approved picture.
      final spare = _SelectRideState._handleHeight - _handleRow;
      final floor = payLine + (_v38FooterTopGap - spare) * (1 - reveal) + 0.5;
      final listBox = viewport.findRenderObject();
      final listTop = listBox is RenderBox && listBox.attached
          ? listBox.localToGlobal(Offset.zero).dy - 0.5
          : 0.0;
      final own = place(chosen);
      if (own != null && own.top < listTop - 0.5) {
        // Scrolled above the view (the list was scrolled at HIGH): the
        // list brings it back to the view's top (a row above the view is
        // not drawn, so it cannot swap down).
        position.jumpTo(
          (position.pixels - (listTop - own.top)).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _r5SwapSelected();
        });
        return;
      }
      if (own != null && own.bottom > floor) {
        // The first row seen from the bottom: the lowest one that starts
        // in view (a sliver under 20 pt does not count).
        int? into;
        for (var i = chosen - 1; i >= 0; i--) {
          if (_r5.swapItems[i] == null) continue; // a heading
          final at = place(i);
          if (at == null) continue;
          if (at.top >= listTop && at.top < floor - 20) {
            into = i;
            break;
          }
        }
        final to = into == null ? null : place(into);
        if (into != null && to != null) {
          took = into;
          // Its own place must be inside the view to be painted (the
          // view's bottom without the room is the sheet's bottom).
          if (listBox is RenderBox && listBox.attached) {
            final sheetBottom =
                listBox.localToGlobal(Offset.zero).dy +
                listBox.size.height -
                _r5.swapRoom.value;
            final need = (math.max(0.0, own.bottom - sheetBottom) + 40)
                .ceilToDouble();
            room = math.max(_r5.swapRoom.value, need);
          }
          next = {
            for (var i = into; i < chosen; i++) i: own.height,
            // Its bottom on that place's bottom, never past the pay row;
            // at LOW, its bottom on the pay card.
            chosen: atLow
                ? floor - 0.5 - own.bottom
                : math.min(to.bottom - own.bottom, floor - 0.5 - own.bottom),
          };
        }
      }
      // At LOW with no row to swap with (it is the list's first row): its
      // bottom still on the pay card.
      if (took == null && atLow && own != null) {
        next = {chosen: floor - 0.5 - own.bottom};
      }
    }
    // To 0.1 pt, so the look-again below settles.
    next = next.map((k, v) => MapEntry(k, (v * 10).roundToDouble() / 10));
    if (room != _r5.swapRoom.value) _r5.swapRoom.value = room;
    final was = _r5.swaps.value;
    final changed = took != was.into || !mapEquals(next, was.moves);
    if (changed) _r5.swaps.value = (into: took, moves: next);
    // Rows still settling (the LOW card's foot grows in the frame the sheet
    // stops) move after this: look again once that frame is laid out, and
    // again until nothing changes.
    if (changed || !again) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _r5SwapSelected(again: true);
      });
      if (changed) WidgetsBinding.instance.scheduleFrame();
    }
  }

  // Kept (Rule 21): the owner's reference keeps the list's scroll at LOW.
  // ignore: unused_element
  void _r5ListToTop() {
    final scroll = _r5.scroll;
    if (scroll == null || !scroll.hasClients) return;
    final position = scroll.positions.last;
    if (position.pixels != position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
    }
  }

  /// The switch re-measures the low card, and the sheet's new stops
  /// restart its scroll position a few frames later (which stops a list
  /// animation): wait for that, and go again once if it was cut short.
  Future<void> _scrollSelectedIntoViewSoon() async {
    for (var i = 0; i < 3; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final id = _selection.selectedRideId;
    await _scrollSelectedIntoView();
    if (!mounted || id != _selection.selectedRideId) return;
    await _scrollSelectedIntoView();
  }

  /// CHOOSE-RIDE-REDESIGN R-5: after a switch, the chosen ride shows whole
  /// between the list's top and the pay line (no move when it already
  /// does; none under reduce motion's animation).
  Future<void> _scrollSelectedIntoView() async {
    final media = _media;
    final scroll = _r5.scroll;
    final id = _selection.selectedRideId;
    if (!mounted || media == null) return;
    // At the low stop the list is hidden and kept at its top.
    if (_sheetSlide.value < 0.02 || _settledStop == 0) return;
    // The push shows the chosen ride at the list's top below full.
    if (!_r5.push.full) return;
    if (scroll == null || !scroll.hasClients) return;
    final position = scroll.positions.last;
    final viewport = position.context.notificationContext;
    if (viewport == null) return;
    final tile = _findKeyed(viewport, ValueKey('select-ride-tile-$id'));
    final box = tile?.findRenderObject();
    final viewBox = viewport.findRenderObject();
    if (box is! RenderBox || !box.attached || viewBox is! RenderBox) return;
    final rowTop = box.localToGlobal(Offset.zero).dy;
    final rowBottom = rowTop + box.size.height;
    final viewTop = viewBox.localToGlobal(Offset.zero).dy;
    final payLine = media.size.height - _footerHeight(media);
    double delta = 0;
    if (rowBottom > payLine) {
      delta = rowBottom - payLine + 8;
    } else if (rowTop < viewTop) {
      delta = rowTop - viewTop;
    }
    if (delta.abs() < 0.5) return;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (MoveraMotion.reduced(context)) {
      position.jumpTo(target);
      return;
    }
    await position.animateTo(
      target,
      duration: MoveraMotion.of(context, selectRideSnapDuration),
      curve: selectRideSnapCurve,
    );
  }

  RouteFitPlan? _routeFitPlan() {
    if (!mounted) return null;
    final pickup = _pickupPosition;
    final destination = widget.destinationPosition;
    final media = MediaQuery.of(context);
    final samePoint =
        (pickup.latitude - destination.latitude).abs() < 0.00008 &&
        (pickup.longitude - destination.longitude).abs() < 0.00008;
    if (samePoint) {
      return (
        key: 'point|${pickup.latitude}|${pickup.longitude}',
        move: () => AppScope.instance.maps.animateCamera(
          GeoPoint(pickup.latitude, pickup.longitude),
          zoom: 14.4,
        ),
      );
    }
    // D-009: the map sits behind the (initially expanded) sheet, so frame
    // both pins in the part of the map the sheet leaves visible.
    final minSheet = _minSheet(media);
    final slideTarget = _fitSlideTarget;
    final slide = slideTarget ?? _sheetSlide.value;
    // Rider job 3 (Fable): the full stop has no framing of its own; it
    // keeps the middle stop's (middle <-> full sends no camera command).
    final sheetHeight = selectRideFramingSheet(
      sheet: minSheet + (_maxSheet(media) - minSheet) * slide,
      middle: _midSheet(media),
    );
    // Rider job 3 (Fable step 2b): a snap the sheet makes (header release,
    // handle tap) moves the camera with it: the sheet's duration and
    // curve. The first fit and a road that loads keep the flight.
    final duration = slideTarget == null
        ? null
        : MoveraMotion.of(context, selectRideSnapDuration);
    final fit = _routeFrame(media, sheetHeight);
    return (
      // What decides the framing: the points, the road and the sheet's
      // height to ~10 px (a settle lands within a few px of its stop).
      key: [
        pickup.latitude,
        pickup.longitude,
        destination.latitude,
        destination.longitude,
        identityHashCode(_roadRoutePoints),
        media.size.width.round(),
        media.size.height.round(),
        media.padding.top.round(),
        _searchBarObstruction.round(),
        ((sheetHeight - minSheet) / 10).round(),
        _promoBandRise.round(),
      ].join('|'),
      // The map may be gone or not laid out yet; the scheduler keeps the
      // camera where it is and flies again on the next request.
      move: () => AppScope.instance.maps.fitBounds(
        fit.southwest,
        fit.northeast,
        padding: fit.padding,
        duration: duration,
        curve: duration == null ? null : selectRideSnapCurve,
      ),
    );
  }
}

/// CHOOSE-RIDE-REDESIGN R-5: what the sheet and the map keep between
/// builds (the labels shown, the chosen ride they were for, the sheet's
/// list controller, owned and disposed by the sheet).
class _SelectRideR5 {
  SelectRideRouteLabels? labels;

  /// The stop the chosen ride was last brought into view at.
  double? viewStop;

  /// Owner: the top bar's full addresses (label, full) and the labels
  /// already asked for.
  (String, String)? fullPickup;
  String? askedPickup;

  /// The close glide (sheet-close-classy.mp4): the list's offset when the
  /// sheet left MIDDLE and the offset that puts the chosen row at the
  /// list's top (where the LOW card sits).
  ({double start, double target, double from})? glide;

  /// How far the glide has gone (0..1); it never runs back.
  double glideDone = 0;

  /// The sheet's height at the last sync (the sticky row's prediction).
  double? lastSheetPixels;

  /// Owner (final): each list item's drawn move (item index -> dy) while
  /// the chosen row has swapped places with the rows above it.
  /// [into] is the place the chosen row took (a change animates).
  final ValueNotifier<({int? into, Map<int, double> moves})> swaps =
      ValueNotifier((into: null, moves: const {}));

  /// How far the list's view runs below the sheet while the chosen row is
  /// swapped up from below (0 otherwise: off-screen rows stay out of view).
  final ValueNotifier<double> swapRoom = ValueNotifier(0);

  /// The height of the row above the first card at the last build: a
  /// promotion that arrives or goes makes it another one.
  double? handleRow;

  /// The middle stop at the last build.
  double middleWas = 0;

  /// How far the other rows' descriptions have their room: 0 at MIDDLE, 1 at
  /// FULL ([RowGrow]); [laidGrow]: as the rows are laid out now.
  final ValueNotifier<double> grow = ValueNotifier(0);
  double laidGrow = 0;

  /// How far under the list's top its rows begin to show ([_ListEdge]).
  final ValueNotifier<double> edge = ValueNotifier(0);

  /// Owner 2026-12-10: the HIGH chips' choice (Recommended / Delivery /
  /// Fastest).
  _RideSort sort = _RideSort.recommended;

  /// The list's items in order, by ride id (null: a heading).
  List<String?> swapItems = const [];

  /// The chosen row is drawn over the list (pushed up): its slot in the
  /// list is then left empty.
  final ValueNotifier<bool> overlayOn = ValueNotifier<bool>(false);

  /// The drawn chosen row's height (last layout).
  double? overlayHeight;

  /// The chosen row's own slot in the list area (measured after layout).
  final ValueNotifier<double?> slotTop = ValueNotifier<double?>(null);

  /// The Personal / Business choice (shared with Wallet & Payments).
  bool business = false;
  bool profileLoaded = false;
  String? selectedId;
  ScrollController? scroll;

  /// Plan job 11: where the white sheet begins on the screen (its own top,
  /// or the promotion row's), written once per frame before everything that
  /// follows it: the map, the logo, the list.
  final ValueNotifier<double> sheetTop = ValueNotifier(double.nan);

  /// The push of the list, how far the sheet is held back at a touch, how
  /// hard the chosen card is felt, and whether rows are under the list's edge.
  final _PushState push = _PushState();
  final ValueNotifier<double> hold = ValueNotifier(0);
  final ValueNotifier<double> press = ValueNotifier(0);
  final ValueNotifier<bool> under = ValueNotifier(false);
  final GlobalKey bodyKey = GlobalKey();
  final GlobalKey listKey = GlobalKey();

  /// Plan job 11: the map box's own place and the logo's padding for the
  /// sheet where it is, the two framings, and the newest camera place.
  final ValueNotifier<({EdgeInsets padding, double lift})> mapPlace =
      ValueNotifier((padding: EdgeInsets.zero, lift: 0));
  ({String key, CameraPosition low, CameraPosition middle})? frames;
  ({CameraPosition from, Duration since})? join;
  final SheetCameraLink camera = SheetCameraLink(
    place: (pose) => selectRideMayMoveMap()
        ? AppScope.instance.maps.placePose(pose)
        : Future<void>.value(),
  );

  /// The chips' whole height, the chosen card's height at full, and where the
  /// list ends at full and at the middle stop ([_measureListEnd]).
  double chips = 0;
  double fullCard = 0;
  ({
    String list,
    String? chosen,
    double readFull,
    double readMiddle,
    double full,
    double middle,
  })?
  listEnd;

  /// The middle stop's height kept over a tap ([_keepMiddle]).
  ({Object key, double height})? middle;

  /// Plan job 11: the sheet runs to a stop by [runs]' last animation; a
  /// finger caught it on the way.
  int runs = 0;
  bool running = false;
  bool caught = false;

  /// Plan job 11: the finger's speed, for the spring at the lift.
  VelocityTracker? lift;
}

final Expando<_SelectRideR5> _selectRideR5 = Expando<_SelectRideR5>(
  'select-ride-r5',
);

/// The element under [root] whose widget has [key] (null: not built).
Element? _findKeyed(BuildContext root, Key key) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (e.widget.key == key) {
      found = e;
      return;
    }
    e.visitChildElements(visit);
  }

  (root as Element).visitChildElements(visit);
  return found;
}
