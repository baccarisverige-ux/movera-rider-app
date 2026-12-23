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
    return setPickupWalkLines(walk.points, _walkZoom);
  }

  void _forgetWalk() {
    _walkGeneration += 1;
    _walk = null;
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
  }
}
