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
    if (mounted) _measureCardPeek();
  }

  /// Small stop = the card stack's top + 72 px, so the rider sees the top
  /// of the cards (owner 2026-12-03). Measured only while the sheet rests on
  /// its small stop, never mid-drag.
  void _measureCardPeek() {
    if (!mounted || _sheetMoving || !_sheetController.hasClient) return;
    final media = MediaQuery.maybeOf(context);
    final offset = _sheetController.metrics?.offset;
    final stack = _cardStackKey.currentContext?.findRenderObject();
    final sheet = _sheetCardKey.currentContext?.findRenderObject();
    if (media == null || offset == null) return;
    if (stack is! RenderBox || sheet is! RenderBox) return;
    if (!stack.attached || !sheet.attached) return;
    final small = _smallSheet(media);
    if ((offset - small).abs() > 1.5) return;
    final top =
        stack.localToGlobal(Offset.zero).dy -
        sheet.localToGlobal(Offset.zero).dy;
    // (the key sits on the body, under the 22 px handle)
    final peek = top + 22 + 72;
    final current = _cardPeek;
    // Owner 2026-12-04 ("snaps back"): measured once. The search copy above
    // the cards changes length over time; re-measuring moved the small stop
    // (382 -> 332) right after the rider had put the sheet there.
    if (current != null) return;
    setState(() => _cardPeek = peek);
    final next = _smallSheet(media);
    if ((next - small).abs() > 1.5) {
      _sheetController.animateTo(
        SheetOffset.absolute(next),
        duration: MoveraDurations.normal,
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Small stop (owner 2026-12-03): shows the top of the cards.
  double _smallSheet(MediaQueryData media) {
    final min = _minSheet(media);
    // N4: while the raise card shows, its own resting height (it is the
    // thing to reach; the cards wait below it).
    if (_match.showPriceBump) return min;
    final peek = _cardPeek ?? (min - media.padding.bottom + 102);
    final roof = _maxSheet(media) - 160;
    return math.max(min, math.min(peek + media.padding.bottom, roof));
  }

  /// The three SEARCH stops: small, half, full.
  List<double> _searchSnaps(MediaQueryData media) {
    final small = _smallSheet(media);
    final full = _maxSheet(media);
    return [
      small,
      if (full - small > 160) (small + full) / 2,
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
    final maxH = media.size.height - media.padding.top - 72;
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
