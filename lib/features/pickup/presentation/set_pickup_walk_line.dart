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
    final right = media.size.width / 2 - room;
    final up = pinY - media.padding.top - 56 - room;
    final sheet = _covers.covered;
    // The location button and the logo stand on a line over the sheet.
    final line = LogoOverSheet.logoMiddle + LogoOverSheet.legalRoom;
    final down = media.size.height - sheet - line - pinY - room;
    if (right <= 0 || up <= 0 || down <= 0) return;
    // The metres one point stands for, at the least.
    var perPoint = 0.0;
    for (final p in way) {
      final north = (p.latitude - _center.latitude) * 111320;
      final east =
          (p.longitude - _center.longitude) *
          111320 *
          math.cos(_center.latitude * math.pi / 180);
      perPoint = [
        perPoint,
        east.abs() / right,
        north > 0 ? north / up : -north / down,
      ].reduce(math.max);
    }
    if (perPoint <= 0) return;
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
