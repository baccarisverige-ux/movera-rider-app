part of 'home.dart';

/// L-RIDER-QA-LIVE-HOMEMAP: the web builds Home's map in the frame Home is
/// shown, not while it waits unseen for LOW ([Home.hideUntilLow]). Opacity
/// 0 paints nothing, and the web creates the Google map only when its
/// platform view is painted: a map built before the reveal (Maps
/// JavaScript already loaded, the fast start) was never created. iPhone
/// and Android (false) build it while unseen, as before.
@visibleForTesting
bool homeBuildsMapAtReveal = kIsWeb;

/// Home sheet mechanics (gesture start, settle, stops, hold, open/close),
/// moved out of home.dart (Rule 25, 2 stops step S1); state stays on Home.
extension _HomeSheetMechanics on _HomeState {
  bool _onHomeSheetNotification(SheetNotification n) {
    if (n is SheetDragEndNotification || n is SheetDragCancelNotification) {
      _sheetFingerDown = false;
      // A release right on a stop moves nothing: read the rest anyway.
      _scheduleSettleCheck();
    }
    if (n is SheetDragStartNotification) {
      _sheetFingerDown = true;
      // No dead zone: the drag recogniser starts only after the
      // touch slop and drops that distance; give it back to the sheet once,
      // so the finger keeps its grab point.
      final down = _pointerDownY;
      // Not while the page scrolls at full: there the scroll view drives the
      // drag (a carry would also break smooth_sheets' |applied| <= |delta|).
      if (down != null && !_glideCaught && !_sheetScrolls) {
        final lost = down - n.dragDetails.globalPosition.dy;
        if (lost.abs() <= 48) _homeSheetPhysics.carryOnce(lost);
      }
      if (_glideCaught) _dragDuringHold = true;
      final offset = _homeSheetController.metrics?.offset;
      if (offset != null) {
        for (final stop in _sheetCtl.stops) {
          if ((offset - stop).abs() <= 1.5) {
            _gestureOrigin = stop;
            break;
          }
        }
        _gestureOrigin ??= offset;
      }
    }
    return false;
  }

  /// The promotion the sheet's row shows: none while [PromoTab] replaces
  /// the row (owner 2026-12-11, [HomePromotionRow]).
  RiderPromotion? get _sheetPromotion =>
      HomePromotionRow.enabled ? AppScope.instance.promotion.active : null;

  void _onPromotionChanged() {
    if (!mounted) return;
    // Only re-seat a sheet resting at its low stop; never pull back a sheet
    // the rider (or "Where to?") is opening.
    final previousLow = _lastSettledSnap;
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    // Owner round 1: resting, not passing. A sheet that left its last stop
    // (a drag, a fling) has no settled snap; it gets the promotion when it
    // settles low again (_trackSettledSnap). Before the very first seat the
    // sheet rests at its initial low offset.
    final restingLow =
        offset != null &&
        (previousLow != null
            ? offset <= previousLow + 1.5
            : !_hadFirstSeat && (offset - _sheetMinPixels).abs() <= 1.5);
    final wasLow =
        !_destinationSheetOpen &&
        restingLow &&
        offset < _sheetMinPixels + ResSize.h * 20;
    if (!wasLow && _homeSheetController.hasClient) return;
    final firstSeat = _lastSettledSnap == null;
    // ignore: invalid_use_of_protected_member
    setState(() => _promotion = _sheetPromotion);
    if (!wasLow) return;
    // HOME-LOW-STOP-TUCK (PLAN OK 1): a sheet at LOW stays at LOW; the LOW
    // measure re-seats it at the new LOW (_measureLowStop).
    if (offset < _sheetMinPixels - 1.5) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_homeSheetController.hasClient) return;
      if (_destinationSheetOpen) return;
      unawaited(
        _animateHomeSheetTo(
          SheetOffset.absolute(_sheetMinPixels),
          // Right after launch the sheet simply opens at the right height.
          duration: firstSeat
              ? const Duration(milliseconds: 1)
              : HomeSheetMotion.duration,
        ),
      );
    });
  }

  /// APPLEBAR 1.1: the one bar top changed (the system bar measured, or it
  /// failed back to today's bar). The sheet's stops follow; a sheet resting
  /// at its low stop is re-seated at the new one at once.
  void _onBarTopChanged() {
    if (!mounted) return;
    final oldLow = _lowSeen;
    final oldLowStop = _lowStopSeen;
    // ignore: invalid_use_of_protected_member
    setState(() {});
    _reseatLowFrom(oldLow, oldLowStop);
  }

  /// A finger left the sheet: a re-seat held back while it was down runs.
  void _sheetPointerGone() {
    final from = _reseatDeferredFrom;
    if (_pointersOnSheet > 0 || from == null) return;
    _reseatDeferredFrom = null;
    _reseatLowFrom(from.$1, from.$2);
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Puts the sheet at [pixels] (1 ms). Not in the frame's own callbacks: on
  /// the web a move that ends in this frame has not been told so yet, and a
  /// new move started before that makes the sheet package throw.
  Future<void> _putSheetAt(double pixels) async {
    await Future<void>.microtask(() {});
    if (!mounted || !_homeSheetController.hasClient) return;
    await _homeSheetController.animateTo(
      SheetOffset.absolute(pixels),
      duration: const Duration(milliseconds: 1),
    );
  }

  /// Moves a sheet resting at [oldLow] to today's low stop (1 ms).
  /// HOME-LOW-STOP-TUCK (PLAN OK 1): one resting at [oldLowStop] (LOW) goes
  /// to the new LOW, never MIDDLE.
  void _reseatLowFrom(double oldLow, [double? oldLowStop]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_homeSheetController.hasClient) return;
      final offset = _homeSheetController.metrics?.offset;
      // Still where Home itself put it: it goes along with the stop, also
      // when the new, lower stop made it look open for a moment.
      final seat = _seat;
      final seated =
          seat != null && offset != null && (offset - seat).abs() <= 1.5;
      if (_destinationSheetOpen && !seated) return;
      // Fable item 7: never move a sheet under a finger (a late system bar
      // measure); the re-seat waits for the finger to lift.
      if (_sheetFingerDown || _pointersOnSheet > 0) {
        _reseatDeferredFrom ??= (oldLow, oldLowStop);
        return;
      }
      final low = _sheetLowPixels;
      if (offset != null &&
          oldLowStop != null &&
          low != null &&
          (offset - oldLowStop).abs() <= 1.5) {
        if ((offset - low).abs() <= 0.5) return;
        unawaited(_putSheetAt(low));
        return;
      }
      if (offset == null || (!seated && (offset - oldLow).abs() > 1.5)) return;
      if ((offset - _sheetMinPixels).abs() <= 0.5) {
        _syncHomeSheetState();
        return;
      }
      if (seated) _seat = _sheetMinPixels;
      unawaited(_putSheetAt(_sheetMinPixels));
    });
  }

  /// Owner 2026-12-10 ([Home.opensAtLow]): once both stops are measured on
  /// opening (the sheet is launched at the down stop, where they are read),
  /// the sheet moves to LOW in one frame. Once only; never under a finger,
  /// never after the rider moved the sheet, never with a flow on top.
  void _openAtLowOnce([int tries = 20]) {
    if (_openedAtLow || !Home.opensAtLow) return;
    if (_sheetBoxes == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _openedAtLow || !_homeSheetController.hasClient) return;
      // Open by the rider, not by a stop that moved under a sheet Home
      // itself had seated there.
      if (_destinationSheetOpen && _seat == null) {
        _revealAtLow();
        return;
      }
      if (_sheetFingerDown || _pointersOnSheet > 0) {
        // The rider has the sheet: leave it where they put it.
        _openedAtLow = true;
        _revealAtLow();
        return;
      }
      final offset = _homeSheetController.metrics?.offset;
      final low = _sheetLowPixels;
      // Only from the down stop, where Home launched it: while the sheet is
      // still being seated there (its first measure), look again next frame.
      if (offset == null ||
          low == null ||
          (offset - _sheetMinPixels).abs() > 1.5) {
        if (tries > 0) {
          _openAtLowOnce(tries - 1);
        } else {
          _revealAtLow();
        }
        return;
      }
      _openedAtLow = true;
      _mapPadStop = low;
      _logoStop = low;
      // Unseen ([_hiddenUntilLow]): Home shows once the sheet is there.
      unawaited(_putSheetAt(low).whenComplete(_revealAtLow));
    });
    // The settled measure needs no new frame of its own: ask for one so the
    // move runs now.
    WidgetsBinding.instance.scheduleFrame();
  }

  /// Owner TestFlight 2026-12-10: Home opened at MIDDLE and then slid to
  /// LOW. Until the sheet stands at LOW, Home's map and sheet are not
  /// painted (opacity 0, the screen's own colour shows); then they show at
  /// once, already at LOW: no frame at MIDDLE, no slide.
  Widget _untilLow(Widget? home) => Opacity(
    key: const ValueKey('home-until-low'),
    opacity: _hiddenUntilLow ? 0 : 1,
    child: home,
  );

  /// The web keeps the map out until Home is shown ([homeBuildsMapAtReveal]):
  /// the locating surface stands in, unseen like the rest of Home.
  bool get _mapWaitsForReveal => homeBuildsMapAtReveal && _hiddenUntilLow;

  /// Shows Home anyway if LOW cannot be reached in [Home.lowRevealTimeout].
  void _armLowReveal() {
    if (!_hiddenUntilLow) return;
    _lowRevealTimer = Timer(Home.lowRevealTimeout, _revealAtLow);
  }

  /// Paints Home (it waited, unpainted, for the sheet to stand at LOW).
  void _revealAtLow() {
    _lowRevealTimer?.cancel();
    _lowRevealTimer = null;
    if (!_hiddenUntilLow) return;
    _hiddenUntilLow = false;
    // ignore: invalid_use_of_protected_member
    if (mounted) setState(() {});
  }

  /// Light haptic when the sheet settles on one of its three stops.
  void _trackSettledSnap(double offset) {
    if (_homeSheetController.metrics == null) return;
    final stops = _sheetCtl.stops;
    for (final snap in stops) {
      final atFull = snap == stops.last;
      // Past full (the rubber edge) is still full: the page stays scrolled.
      if (atFull ? offset < snap - 1.5 : (offset - snap).abs() > 1.5) continue;
      if (!_sheetFingerDown) {
        if (atFull != _restingAtFull) {
          // ignore: invalid_use_of_protected_member
          setState(() => _restingAtFull = atFull);
          // The page is back at its start (see [_sheetContentHost]).
          if (!atFull) _bodyScroll.value = 0;
        }
        // At rest: the gesture is over, so a programmatic move (animateTo
        // ends with a release at zero speed) snaps from where it lands.
        _gestureOrigin = null;
        // HOME-LOW-STOP-TUCK: the camera padding follows the settled stop.
        final pad = snap < _sheetMinPixels - 1.5 ? snap : null;
        if (pad != _mapPadStop || snap != _logoStop) {
          // ignore: invalid_use_of_protected_member
          setState(() {
            _mapPadStop = pad;
            _logoStop = snap;
          });
        }
      }
      final last = _lastSettledSnap;
      if (last != null && (last - snap).abs() < 1.5) return;
      _lastSettledSnap = snap;
      // Not on the very first seat at launch: only a sheet the rider moved.
      if (last != null || _hadFirstSeat) HapticFeedback.selectionClick();
      _hadFirstSeat = true;
      if (snap == _sheetMinPixels && _promotion != _sheetPromotion) {
        _onPromotionChanged();
      }
      return;
    }
    if (!_sheetFingerDown && _restingAtFull) {
      // ignore: invalid_use_of_protected_member
      setState(() => _restingAtFull = false);
    }
    final last = _lastSettledSnap;
    if (last != null && (offset - last).abs() > 6) _lastSettledSnap = null;
  }

  /// The sheet's snap grid: 3 stops, low, middle and full (owner
  /// 2026-12-07, "Keep exactly these 3"); [HomeSheetMotion.releaseTarget].
  HomeThreeStopSnapGrid get _homeSnapGrid => HomeThreeStopSnapGrid(
    stops: () => _sheetCtl.stops,
    origin: () => _gestureOrigin,
  );

  /// Unused since the 3 stops (kept under Rule 21): the four-stop,
  /// one-stop-per-gesture grid.
  // ignore: unused_element
  MoveraOneStopSnapGrid get _legacyOneStopGrid => MoveraOneStopSnapGrid(
    snaps: _sheetCtl.legacyStops,
    origin: () => _gestureOrigin,
    minFlingSpeed: 520,
  );

  void _catchGlide(int pointer) {
    // One finger holds; another finger meanwhile (a tap on the bar) does
    // not catch again or release it.
    if (_glideCaught || !_homeSheetController.hasClient) return;
    final offset = _homeSheetController.metrics?.offset;
    if (offset == null) return;
    final resting = _sheetCtl.stops.any((s) => (offset - s).abs() <= 1.5);
    if (resting) return;
    _glideCaught = true;
    _touchCaughtGlide = true;
    _holdPointer = pointer;
    _heldAt = offset;
    _dragDuringHold = false;
    unawaited(
      // smooth_sheets ignores an animateTo to the offset it already has,
      // so the hold aims a thousandth of a pixel away over a long time:
      // the sheet stays put until a drag or the release replaces it.
      _homeSheetController.animateTo(
        SheetOffset.absolute(offset + 0.001),
        duration: const Duration(days: 1),
        curve: Curves.linear,
      ),
    );
  }

  void _releaseCaught(int pointer) {
    if (!_glideCaught || pointer != _holdPointer) return;
    _glideCaught = false;
    // A drag during this touch snaps by its own release, whichever of the
    // pointer-up and the sheet's drag-end comes first (Fable, final read).
    if (_dragDuringHold || !_homeSheetController.hasClient) return;
    final heldAt = _heldAt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dragDuringHold || !_homeSheetController.hasClient) {
        return;
      }
      final offset = _homeSheetController.metrics?.offset;
      if (offset == null) return;
      // Something else moved the sheet meanwhile (a programmatic move): it
      // wins.
      if (heldAt == null || (offset - heldAt).abs() > 0.01) return;
      unawaited(
        _sheetCtl.animateTo(
          SheetOffset.absolute(_homeSnapGrid.targetFor(offset, 0)),
        ),
      );
    });
  }

  /// Safety exit for the hold (Fable, final read): Home covered by a route,
  /// a tab selected, or the app in the background ends it, so a missed
  /// pointer-up never leaves the sheet frozen between stops.
  void _endHold() {
    if (!_glideCaught) return;
    _glideCaught = false;
    if (!_homeSheetController.hasClient) return;
    final offset = _homeSheetController.metrics?.offset;
    if (offset == null) return;
    // At once, not after a frame: in the background no frame comes.
    unawaited(
      _sheetCtl.animateTo(
        SheetOffset.absolute(_homeSnapGrid.targetFor(offset, 0)),
      ),
    );
  }

  /// Reads where the sheet rests once it has been still for a moment.
  void _scheduleSettleCheck() {
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(milliseconds: 140), () {
      if (!mounted || !_homeSheetController.hasClient) return;
      final settled = _homeSheetController.metrics?.offset;
      if (settled == null) return;
      // A drag that the page's scroll view handed to the sheet may end
      // without the sheet's own notice: no finger down, no drag.
      if (_pointersOnSheet == 0) _sheetFingerDown = false;
      _trackSettledSnap(settled);
      _syncWebOverlay(settled);
    });
  }

  /// Whether the glass bar has a page behind it to blur.
  void _syncBehindBar() {
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    final low = _sheetLowPixels;
    _behindBar.value =
        _tab.value == HomeTabs.home &&
        offset != null &&
        (low == null || offset > low + 1.5);
  }

  void _syncHomeSheetState() {
    if (!mounted || !_homeSheetController.hasClient) return;
    final offset = _homeSheetController.metrics?.offset;

    if (offset == null) return;

    _scheduleSettleCheck();
    _syncBehindBar();

    // Home sheet v3e (Fable on step 1): "open" (the white wash, back
    // lowers it) is above the old stop 2, so the middle stop and full are
    // both open (unchanged by the 3 stops).
    // APPLEBAR 1.3: with 2 stops, open = above the down stop.
    final expanded = offset > _sheetMinPixels + ResSize.h * 8;
    if (expanded != _destinationSheetOpen) {
      // ignore: invalid_use_of_protected_member
      setState(() => _destinationSheetOpen = expanded);
    }
  }

  // Unused since Where to? slides from the bar (owner 2026-11-17); kept
  // under Rule 21 (nothing is deleted without the owner).
  // ignore: unused_element
  Future<void> _openDestinationSheet() async {
    if (!_destinationSheetOpen) {
      // ignore: invalid_use_of_protected_member
      setState(() => _destinationSheetOpen = true);
    }
    await _sheetCtl.open();
  }

  void _closeDestinationSheet() {
    if (_destinationSheetOpen) {
      // ignore: invalid_use_of_protected_member
      setState(() => _destinationSheetOpen = false);
    }
    // HOME-LOW-STOP-TUCK (PLAN OK 1): a tab keeps LOW; a closing route
    // flow lifts LOW to MIDDLE itself (_runRouteFlow).
    final offset = _homeSheetController.metrics?.offset;
    if (offset != null && offset < _sheetMinPixels - 1.5) return;
    _sheetCtl.close();
  }

  /// The grab line: up one stop; at full nothing (home sheet v3e step 1).
  void _toggleHomeSheet() => _sheetCtl.toggle();

  /// The grab line's screen-reader action (v3e step 3): up one stop, and at
  /// full (where the line is not drawn) down one stop, so nobody is stuck.
  void _sheetHandleAction() {
    if (_sheetCtl.isAtTop) {
      _sheetCtl.stepDown();
    } else {
      _sheetCtl.toggle();
    }
  }
}
