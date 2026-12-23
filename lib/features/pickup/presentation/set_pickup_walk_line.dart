part of 'set_pickup_page.dart';

/// The way to walk to a pickup used before: the line on the map and the
/// minutes in the card. Both only from an answer of [PickupWalk]; nothing is
/// asked when the zone's setting is off or the pickup is farther away than
/// the zone's longest distance.
extension _SetPickupWalkLine on _SetPickupPageState {
  /// The rider stands at the pin already: no way to show.
  static const double _nearMeters = 15;

  Set<Polyline> get _walkLines {
    final walk = _walk;
    if (walk == null || !_showsPlaceUsedBefore || _staged) {
      return const <Polyline>{};
    }
    return walkLines(walk.points, _walkZoom);
  }

  void _forgetWalk() {
    _walkGeneration += 1;
    _walk = null;
  }

  /// Once the map is there and the sheet, now with the minutes, has its
  /// height (it is read at the end of a frame).
  void _showWholeWalkSoon() {
    // Not before the map has come closer: then it goes there at once.
    if (_map == null || _walk == null || _closerTimer != null) return;
    final frames = WidgetsBinding.instance;
    frames.addPostFrameCallback((_) {
      frames
        ..addPostFrameCallback((_) => _showWholeWalk())
        ..ensureVisualUpdate();
    });
    frames.ensureVisualUpdate();
  }

  /// As close as the whole way and both its ends fit over the sheet, never
  /// wider than Set pickup opened before; only while the rider has not
  /// zoomed himself.
  void _showWholeWalk() {
    final way = _walk?.points;
    if (!mounted || way == null || _walkLines.isEmpty || !_zoomAsOpened) return;
    final media = MediaQuery.of(context);
    final pinY = media.size.height * SetPickupPage.pinFraction;
    // The dot has a ring of 22 points; the globe stands over the sheet.
    const room = 34.0;
    final side = media.size.width / 2 - room;
    final up = pinY - media.padding.top - 56 - room;
    // The logo stands on a line over the sheet, the location button higher:
    // the way ends beside the button or over it, whichever is closer.
    final floor = media.size.height - _covers.covered - pinY - room;
    final low = floor - LogoOverSheet.logoMiddle - LogoOverSheet.legalRoom;
    const button =
        _SetPickupSpotLook._hereCircle + _SetPickupSpotLook._hereRoom;
    final perPoint = math.min(
      _metresAPoint(way, side, side - button, up, low),
      _metresAPoint(way, side, side, up, floor - button),
    );
    if (perPoint <= 0 || !perPoint.isFinite) return;
    final fits =
        math.log(
          156543.03392 * math.cos(_center.latitude * math.pi / 180) / perPoint,
        ) /
        math.ln2;
    final zoom = fits.clamp(SetPickupZoom.opened, SetPickupZoom.near);
    // The dashes are as long as in the picture at the zoom it ends at.
    // ignore: invalid_use_of_protected_member
    setState(() => _walkZoom = zoom);
    _zoomTo(zoom);
  }

  /// The metres one point stands for, at the least, so that all of [way]
  /// fits in this room around the pin.
  double _metresAPoint(
    List<LatLng> way,
    double left,
    double right,
    double up,
    double down,
  ) {
    if (left <= 0 || right <= 0 || up <= 0 || down <= 0) {
      return double.infinity;
    }
    var most = 0.0;
    for (final p in way) {
      final north = (p.latitude - _center.latitude) * 111320;
      final east =
          (p.longitude - _center.longitude) *
          111320 *
          math.cos(_center.latitude * math.pi / 180);
      most = [
        most,
        east > 0 ? east / right : -east / left,
        north > 0 ? north / up : -north / down,
      ].reduce(math.max);
    }
    return most;
  }

  Future<void> _loadWalk() async {
    final source = widget.walk ?? AppScope.instance.pickupWalk;
    if (source == null) return;
    // ignore: invalid_use_of_protected_member
    setState(_forgetWalk);
    if (!_showsPlaceUsedBefore) return;
    final generation = _walkGeneration;
    final to = _center;
    PickupWalkRoute? walk;
    try {
      final settings = await source.settingsAt(to);
      if (!settings.on || !mounted) return;
      // Only with a permission already given: this line never asks for one.
      final allowed = await AppScope.instance.location.checkPermission();
      if (allowed != LocationPermission.whileInUse &&
          allowed != LocationPermission.always) {
        return;
      }
      final from = (await _pickup.currentPosition()).position;
      if (from == null || !mounted || generation != _walkGeneration) return;
      final straight = pickupSpotDistanceM(from, to);
      if (straight < _nearMeters || straight > settings.maxMeters) return;
      walk = await source.route(from: from, to: to);
    } catch (_) {
      return;
    }
    if (walk == null ||
        walk.points.length < 2 ||
        walk.minutes < 1 ||
        !mounted ||
        generation != _walkGeneration) {
      return;
    }
    // ignore: invalid_use_of_protected_member
    setState(() {
      _walk = walk;
      _walkZoom = _zoom;
    });
    _showWholeWalkSoon();
  }
}
