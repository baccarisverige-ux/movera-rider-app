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

  /// N4: the raise card is taller than the sheet's resting height (on a
  /// 390 × 844 screen "Set new price" and "Keep waiting" sat below the
  /// screen edge); when it appears the sheet opens to its top once, so the
  /// whole card is in reach. The rider can still pull the sheet down.
  void _openSheetForPriceBump() {
    final show = _match.showPriceBumpCard;
    if (!show) {
      _sheetOpenedForBump = false;
      return;
    }
    if (_sheetOpenedForBump) return;
    _sheetOpenedForBump = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sheetController.hasClient) return;
      final media = MediaQuery.maybeOf(context);
      if (media == null) return;
      _sheetController.animateTo(
        SheetOffset.absolute(_maxSheet(media)),
        duration: MoveraDurations.large,
        curve: MoveraCurves.open,
      );
    });
  }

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
    // N4: while the raise card shows, its own resting height (it is the
    // thing to reach; the cards wait below it).
    if (_match.showPriceBump) return _minSheet(media);
    final h = media.size.height;
    return math.min(h * SearchSheetStops.low, _maxSheet(media) - 96);
  }

  /// The three SEARCH stops: low, mid, high.
  List<double> _searchSnaps(MediaQueryData media) {
    final small = _smallSheet(media);
    final full = _maxSheet(media);
    final mid = _match.showPriceBump
        ? (small + full) / 2
        : media.size.height * SearchSheetStops.mid;
    return [
      small,
      if (mid > small + 48 && mid < full - 48) mid,
      if (full > small + 1) full,
    ];
  }

  /// rider-u110: the sheet never rises over the top bar (Cancel and Safety
  /// Kit sit at padding.top + 8, 48 px tall) or past the screen top; on a
  /// short viewport the panel body scrolls instead.
  double _sheetCeiling(MediaQueryData media) =>
      media.size.height - media.padding.top - 64;

  double _minSheet(MediaQueryData media) {
    final base = _match.showPriceBump ? 520.0 : 332.0;
    return math.min(base + media.padding.bottom, _sheetCeiling(media));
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
