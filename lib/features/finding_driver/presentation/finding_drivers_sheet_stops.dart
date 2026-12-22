part of 'finding_drivers.dart';

// ignore_for_file: invalid_use_of_protected_member

/// The SEARCH sheet's stops and its overlay flags (moved out of
/// finding_drivers.dart for Rule 25). job-rider-sheet-drag (owner
/// 2026-12-03): 3 stops (small shows the top of the cards / half / full);
/// nothing here rebuilds the screen while the sheet is dragged.
extension _FindingDriversSheetStops on _FindingDriversState {
  void _syncSheetOverlay() {
    if (!_sheetController.hasClient) return;
    final media = MediaQuery.maybeOf(context);
    if (media == null) return;
    final offset = _sheetController.metrics?.offset;
    _scheduleRouteFit();
    final expanded = offset != null && offset > _smallSheet(media) + 12;
    if (expanded != _sheetExpanded.value) _setSheetExpanded(expanded);
    final cover = expanded || _match.showPriceBump;
    if (cover == _overlayOn) return;
    _overlayOn = cover;
    setWebOverlayOpen(cover);
  }

  // Owner build 52 (2026-12-04, "when the text on top changes I can't
  // swipe well"): the raise offer is now one small row in the panel, seen at
  // the low stop, so the sheet no longer jumps to the top when it appears
  // (that ran even under the finger) and the stops no longer depend on it.

  void _setSheetExpanded(bool expanded) {
    // Sheet metrics can change mid-layout; never rebuild during a frame.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sheetExpanded.value = expanded;
      });
      return;
    }
    if (mounted) _sheetExpanded.value = expanded;
  }

  /// job-rider-sheet-drag: the sheet came to rest on a stop.
  void _onSheetLanded() {
    _sheetMoving = false;
    _scheduleRouteFit();
  }

  /// Owner reference 2026-12-04 (another ride app's searching sheet): once
  /// the sheet rests on a stop, the WHOLE route (pickup -> stops ->
  /// destination) is fitted, with an eased camera move, into the map above
  /// the sheet - about 150 ms after it stopped (measured 130-200 ms in the
  /// reference), never while the finger is down or the sheet still moves.
  void _scheduleRouteFit() {
    _routeFitTimer?.cancel();
    if (_sheetMoving) return;
    _routeFitTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted || _sheetMoving || !_sheetController.hasClient) return;
      final media = MediaQuery.maybeOf(context);
      final offset = _sheetController.metrics?.offset;
      if (media == null || offset == null) return;
      final stops = _searchSnaps(media);
      final at = stops.where((s) => (s - offset).abs() <= 1.5);
      if (at.isEmpty) return;
      final stop = at.first;
      // Reference: at the top stop only a strip of map is left; the camera
      // keeps the mid framing (no zoom in and out on every visit).
      if (stop >= stops.last - 1.5 && stops.length > 2) return;
      final last = _fittedStop;
      if (last != null && (last - stop).abs() < 1.5) return;
      _fittedStop = stop;
      _fitRoute();
    });
  }

  /// Owner reference 2026-12-04, measured on a 402 x 874 pt phone: the
  /// three stops are 34.0 %, 60.2 % and 86.8 % of the screen height (sheet
  /// height; low = header + progress + first card, high = map reduced to a
  /// top strip). [SearchSheetStops] holds the fractions.
  double _smallSheet(MediaQueryData media) {
    final h = media.size.height;
    return math.min(h * SearchSheetStops.low, _maxSheet(media) - 96);
  }

  /// The three SEARCH stops: low, mid, high.
  List<double> _searchSnaps(MediaQueryData media) {
    final small = _smallSheet(media);
    final full = _maxSheet(media);
    final mid = media.size.height * SearchSheetStops.mid;
    return [
      small,
      if (mid > small + 48 && mid < full - 48) mid,
      if (full > small + 1) full,
    ];
  }

  /// The raise row was opened: when its buttons would stand below the
  /// screen's end (or on the home bar), the sheet goes to the first stop
  /// where they are seen. [rowEnd]: where the closed row ends.
  void _roomForRaise(double rowEnd) {
    final media = MediaQuery.maybeOf(context);
    final offset = _sheetController.hasClient
        ? _sheetController.metrics?.offset
        : null;
    if (media == null || offset == null) return;
    final missing =
        rowEnd +
        RaiseBidRow.openHeight +
        8 -
        (media.size.height - media.padding.bottom);
    if (missing <= 0) return;
    final stops = _searchSnaps(media);
    final stop = stops.firstWhere(
      (s) => s >= offset + missing,
      orElse: () => stops.last,
    );
    if (stop <= offset) return;
    _sheetController.animateTo(
      SheetOffset.absolute(stop),
      duration: MoveraDurations.large,
      curve: Curves.easeOutCubic,
    );
  }

  /// rider-u110: the sheet never rises over the top bar (Cancel and Safety
  /// Kit sit at padding.top + 8) or past the screen top; on a short
  /// viewport the panel body scrolls instead. M3 (L-RIDER-LARGE-TEXT): the
  /// highest stop ends 8 points under the Safety Kit button at every text
  /// size, as on the ride screen (L-SAFETY-SMALL-SCREEN); with normal text
  /// the button is 48 points and the ceiling is as before.
  double _sheetCeiling(MediaQueryData media) =>
      media.size.height - _safetyBottom(media) - 8;

  /// The lower edge of the Safety Kit button: 48 points tall, taller only
  /// with very large text (the same measure as the ride screen's).
  double _safetyBottom(MediaQueryData media) =>
      media.padding.top +
      8 +
      math.max(48.0, media.textScaler.scale(13) * 1.5 + 16);

  double _minSheet(MediaQueryData media) {
    return math.min(332.0 + media.padding.bottom, _sheetCeiling(media));
  }

  double _maxSheet(MediaQueryData media) {
    final minH = _minSheet(media);
    final maxH = math.min(
      media.size.height * SearchSheetStops.high,
      media.size.height - media.padding.top - 72,
    );
    final wanted = maxH < minH + 48 ? minH + 48 : maxH;
    return math.max(minH, math.min(wanted, _sheetCeiling(media)));
  }

  /// A user drag arms the landing (one haptic per release); finger-up
  /// clears [_sheetMoving] even when a body scroll never reached the
  /// physics (Fable NO-GO 2026-12-03).
  bool _onSheetNotification(SheetNotification n) {
    if (n is SheetDragStartNotification) {
      _sheetMoving = true;
      _sheetPhysics.armForUserDrag(_sheetController.metrics?.offset);
    } else if (n is SheetDragEndNotification ||
        n is SheetDragCancelNotification) {
      _sheetMoving = false;
      _sheetPhysics.armForRelease();
    }
    return false;
  }
}

/// Owner reference 2026-12-04: the SEARCH sheet's stops as fractions of the
/// screen height (measured: low 297, mid 526, high 759 of 874 pt).
abstract final class SearchSheetStops {
  static const double low = 0.340;
  static const double mid = 0.602;
  static const double high = 0.868;
}
