// Step 74 split: these State members moved verbatim out of
// waiting_for_driver.dart into an extension, where `setState` is protected.
// ignore_for_file: invalid_use_of_protected_member
part of 'waiting_for_driver.dart';

extension _WaitingLayout on _WaitingForDriverState {
  void _syncSheetOverlay() {
    if (!_sheetController.hasClient) return;
    final media = MediaQuery.maybeOf(context);
    if (media == null) return;
    final offset = _sheetController.metrics?.offset;
    if (offset != _lastSyncedOffset) {
      _lastSyncedOffset = offset;
      _sheetAtRest = false;
    }
    _settleTimer?.cancel();
    // job-rider-sheet-drag: a drag (and its fling) lands through the
    // physics' onLanded; the timer only covers programmatic moves.
    if (!_sheetMoving) {
      _settleTimer = Timer(const Duration(milliseconds: 140), _onSheetSettled);
    }
    if (offset != null) {
      final open = _openness(media);
      _revealOpen.value = open >= 0.5;
      _compactOn.value = open < 0.598;
      _compactTappable.value = open <= 0.476;
    }
    final cover = offset != null && offset > _minSheet(media) + 12;
    if (cover == _overlayOn) return;
    _overlayOn = cover;
    setWebOverlayOpen(cover);
  }

  /// G26-back (contract v0.18.73 `riderBack.beforePickup`,
  /// `lower_sheet_or_nothing`): Android back before pickup. A sheet raised
  /// above its resting stop goes back down to it; otherwise nothing happens
  /// (the screen stays, and cancelling is the close button's job).
  void _lowerSheetOnBack() {
    if (!_sheetController.hasClient) return;
    final media = MediaQuery.maybeOf(context);
    final offset = _sheetController.metrics?.offset;
    if (media == null || offset == null) return;
    final rest = _minSheet(media);
    if (offset <= rest + 1.5) return;
    _sheetController.animateTo(
      SheetOffset.absolute(rest),
      duration: MoveraDurations.normal,
      curve: Curves.easeOutCubic,
    );
  }

  /// Rider job 3 (Fable 2d): at the release the camera leaves for the stop
  /// the sheet will land on (the same choice the physics makes), framed as
  /// the middle stop at most.
  void _fitForRelease(SheetDragEndNotification n, MediaQueryData media) {
    final offset = _sheetController.metrics?.offset;
    if (offset == null) return;
    // smooth_sheets 1.2 flips the drag's velocity into the sheet's own:
    // velocityY > 0 grows the sheet (a drag down gives about -2500), which
    // is what the snap grid takes.
    final target = MoveraSnapGrid(
      snaps: _snaps(media),
    ).targetFor(offset, n.dragDetails.velocityY);
    _mapKey.currentState?.fitForSheet(math.min(target, _minSheet(media)));
  }

  /// job-rider-sheet-drag: the physics says the sheet landed (after the
  /// release and its spring, with the light haptic).
  void _onSheetLanded() {
    _sheetMoving = false;
    _settleTimer?.cancel();
    // Owner reference 2026-12-04: the map re-fits ~150 ms after the sheet
    // stops (measured 130-200 ms), not in the landing frame.
    _settleTimer = Timer(const Duration(milliseconds: 150), _onSheetSettled);
    _measureContent();
  }

  /// The sheet rests on a stop: the map then reframes once, gently (the
  /// camera fit animates), so the driver and the pickup stay above the
  /// sheet. Only the map listens (no screen rebuild).
  void _onSheetSettled() {
    if (!mounted || !_sheetController.hasClient || _sheetMoving) return;
    _sheetAtRest = true;
    _measureContent();
    final media = MediaQuery.maybeOf(context);
    final offset = _sheetController.metrics?.offset;
    if (media == null || offset == null) return;
    for (final snap in _snaps(media)) {
      if ((offset - snap).abs() > 1.5) continue;
      final last = _settledSheet.value;
      if (last != null && (last - snap).abs() < 1.5) break;
      // Another stop: the map rebuilds with the new room and re-fits once.
      _settledSheet.value = snap;
      return;
    }
    // Same stop (or between stops): a fit held back during the move runs.
    _mapKey.currentState?.fitHeldCamera();
  }

  Future<void> _parkMapForStageChange() async {
    if (_mapParked) return;
    _mapParked = true;
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.waiting);
    // G25: a map kept mounted under the next screen (native) stops its
    // camera and marker work until it is shown again.
    _mapKey.currentState?.pauseWhileParked();
    if (mounted) setState(() {});
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Where "my position" stands: 16 points above the sheet, but never higher
  /// than 8 points under the Safety Kit button (its taps are safety's). Null
  /// when there is no room between the two: it is not shown then.
  double? _recenterBottom(MediaQueryData media, double sheet) {
    // The Safety Kit button: 48 points, taller only with very large text.
    final safety = math.max(48.0, media.textScaler.scale(13) * 1.5 + 16);
    final highest =
        media.size.height -
        (media.padding.top + 8 + safety + 8) -
        MoveraIconButton.minTap;
    final bottom = math.min(sheet + 16, highest);
    return bottom < sheet + 4 ? null : bottom;
  }

  void _recenterMap() {
    final eta = _tracking.eta;
    final target = _isInTrip
        ? (eta?.latitude != null && eta?.longitude != null
              ? GeoPoint(eta!.latitude!, eta.longitude!)
              : GeoPoint(
                  _destinationPosition.latitude,
                  _destinationPosition.longitude,
                ))
        : GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude);
    AppScope.instance.camera.focusOnPickup(target);
  }
}
