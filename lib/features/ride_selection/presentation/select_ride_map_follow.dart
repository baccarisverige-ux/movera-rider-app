part of 'select_ride.dart';

/// Plan job 11 (owner 2026-12-22): the map goes with the sheet as one
/// movement: "the speed of the map move is proportional with the new
/// speed", "nice and clean move, not like suddenly move".
///
/// One rule: the sheet's place in, the logo's padding and the camera out,
/// in the same frame. LOW and MIDDLE each have their framing of the route;
/// in between they are mixed by how far the sheet is. Above MIDDLE the map
/// stands still. [selectRideMapFollowsSheet] off (the web): one flight per
/// stop, as before.
extension _SelectRideMapFollow on _SelectRideState {
  /// How far the white part (with the promotion row) stands over the map
  /// box's lower edge, which is the LOW stop.
  double _mapRise(MediaQueryData media, [double? sheet]) {
    final px =
        sheet ??
        (_sheetController.isAttached
            ? _sheetController.pixels + _r5.hold.value
            : _midSheet(media));
    return math.max(0, px - _minSheet(media) + _promoBandRise);
  }

  /// Near full the map box itself goes up with the sheet, so the logo stays
  /// on its edge ([SheetMapRule]).
  double _mapBoxLift(MediaQueryData media, [double? sheet]) =>
      !selectRideMapFollowsSheet
      ? 0
      : SheetMapRule.lift(
          _mapRise(media, sheet) + LogoOverSheet.under,
          room: media.size.height - _minSheet(media),
        );

  /// The logo's padding, the same at top and bottom: it never moves the
  /// map, only the logo.
  EdgeInsets _mapLogoPadding(MediaQueryData media) {
    if (!selectRideMapFollowsSheet) return EdgeInsets.zero;
    final px = media.devicePixelRatio;
    final rise = _mapRise(media) + LogoOverSheet.under - _mapBoxLift(media);
    return EdgeInsets.symmetric(vertical: (rise * px).roundToDouble() / px);
  }

  /// The route's framing with the sheet [sheetHeight] high.
  ({GeoPoint southwest, GeoPoint northeast, double padding}) _routeFrame(
    MediaQueryData media,
    double sheetHeight,
  ) {
    final minSheet = _minSheet(media);
    // The box stands this much higher then: the same framing on the screen.
    final lift = _mapBoxLift(media, sheetHeight);
    return selectRideCameraFit(
      pickup: GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude),
      destination: GeoPoint(
        widget.destinationPosition.latitude,
        widget.destinationPosition.longitude,
      ),
      mapWidth: media.size.width,
      mapHeight: media.size.height - minSheet,
      // Fable D: the promo band above the sheet covers the map too.
      bottomObstruction: sheetHeight - minSheet + _promoBandRise - lift,
      // Owner round 4: the search bar at the top and the road's own
      // points, so neither the line nor a time bubble is cut.
      topObstruction: media.padding.top + _searchBarObstruction + lift,
      route: [
        for (final p in _roadRoutePoints ?? const <LatLng>[])
          GeoPoint(p.latitude, p.longitude),
      ],
    );
  }

  /// What decides the two framings; a new one makes them again.
  String _framesKey(MediaQueryData media) => [
    _pickupPosition.latitude,
    _pickupPosition.longitude,
    widget.destinationPosition.latitude,
    widget.destinationPosition.longitude,
    identityHashCode(_roadRoutePoints),
    media.size,
    media.padding.top,
    _searchBarObstruction,
    _minSheet(media),
    _midSheet(media),
    _promoBandRise,
  ].join('|');

  /// The camera for the sheet where it is now; null: the map or its size is
  /// not known yet, or pickup and drop-off are one place (no framing).
  CameraPosition? _cameraForSheet(MediaQueryData media) {
    if (!_sheetController.isAttached || _oneSpot) return null;
    final low = _minSheet(media);
    final middle = _midSheet(media);
    final key = _framesKey(media);
    var frames = _r5.frames;
    if (frames == null || frames.key != key) {
      CameraPosition? pose(double sheet) {
        final frame = _routeFrame(media, sheet);
        return AppScope.instance.maps.fitPose(frame.southwest, frame.northeast);
      }

      final atLow = pose(low);
      final atMiddle = pose(middle);
      if (atLow == null || atMiddle == null) return null;
      frames = _r5.frames = (key: key, low: atLow, middle: atMiddle);
    }
    final share = middle - low <= 0
        ? 1.0
        : (_sheetController.pixels + _r5.hold.value - low) / (middle - low);
    return SheetCameraLink.between(frames.low, frames.middle, share);
  }

  bool get _oneSpot =>
      (_pickupPosition.latitude - widget.destinationPosition.latitude).abs() <
          0.00008 &&
      (_pickupPosition.longitude - widget.destinationPosition.longitude).abs() <
          0.00008;

  /// The sheet moved: the logo and the camera for this very frame.
  void _mapFollowsTheSheet() {
    final media = _media;
    if (media == null || !selectRideMapFollowsSheet) return;
    _r5.mapPlace.value = (
      padding: _mapLogoPadding(media),
      lift: _mapBoxLift(media),
    );
    if (!_mapGoesWithSheet) {
      _r5.join = null;
      return;
    }
    final before = _r5.frames?.key;
    final pose = _cameraForSheet(media);
    if (pose == null) return;
    final view = mapViewOf(AppScope.instance.maps.controller!);
    if (view.easing) {
      // The sheet moves under a flight (the first framing, a road line):
      // from where the camera is now, softly onto the sheet's way.
      view.interrupt();
      _joinTheSheet(view.pose);
    } else if (before != null && before != _r5.frames?.key) {
      // The framing itself changed (the road line, the promotion row,
      // another car's row): glide onto it.
      _joinTheSheet(view.pose);
    }
    _r5.camera.show(_onTheWay(pose));
  }

  /// The camera leaves [from] and comes softly onto the sheet's way, which
  /// goes on under it: no jump, no flight with a clock of its own.
  void _joinTheSheet(CameraPosition? from) {
    if (from == null || MoveraMotion.reduced(context)) return;
    _r5.join = (from: from, since: _frameTime);
    _nextJoinFrame();
  }

  /// Called with every build: another framing at rest, too, is a glide.
  void _keepMapOnSheet(MediaQueryData media) {
    final frames = _r5.frames;
    if (!selectRideMapFollowsSheet || frames == null) return;
    if (frames.key == _framesKey(media)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mapFollowsTheSheet();
    });
  }

  Duration get _frameTime =>
      SchedulerBinding.instance.currentSystemFrameTimeStamp;

  CameraPosition _onTheWay(CameraPosition pose) {
    final join = _r5.join;
    if (join == null) return pose;
    final gone =
        (_frameTime - join.since).inMicroseconds /
        selectRideSnapDuration.inMicroseconds;
    if (gone >= 1) {
      _r5.join = null;
      return pose;
    }
    return SheetCameraLink.between(
      join.from,
      pose,
      Curves.easeInOut.transform(math.max(0, gone)),
    );
  }

  void _nextJoinFrame() {
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (!mounted || _r5.join == null) return;
      _mapFollowsTheSheet();
      if (_r5.join != null) _nextJoinFrame();
    });
  }

  /// Whether the sheet moves the camera now: not on a map the rider moved
  /// (the next stop takes it back, by a flight, as before), not under a
  /// finger on the map, not on another screen's map.
  bool get _mapGoesWithSheet {
    final map = AppScope.instance.maps.controller;
    if (!selectRideMapFollowsSheet || map == null) return false;
    if (_mapParked || !selectRideMayMoveMap()) return false;
    final view = mapViewOf(map);
    return !view.touching && view.movedByHandAt == null;
  }
}
