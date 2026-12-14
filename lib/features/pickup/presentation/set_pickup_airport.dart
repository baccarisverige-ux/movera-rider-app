part of 'set_pickup_page.dart';

/// AIRPORT-TERMINAL (owner 2026-12-14, contract v0.18.224): Set pickup opens
/// at, or the pin comes to rest at, an enabled airport: the airport screen
/// opens (once per airport), the chosen terminal point becomes the pickup
/// ("ARN · Terminal 5, Stockholm Arlanda"), and there is no 300 m circle.
extension _SetPickupAirport on _SetPickupPageState {
  Future<void> _checkAirport() async {
    AirportRepository? repo;
    try {
      repo = widget.airports ?? AppScope.instance.airports;
    } catch (_) {
      return;
    }
    final at = _center;
    AirportPickup? airport;
    try {
      airport = await repo.at(at.latitude, at.longitude);
    } catch (_) {
      return;
    }
    // The pin moved on meanwhile: its own check answers.
    if (!mounted || _center != at) return;
    // Bug 3 (owner 2026-12-14): no 300 m circle at an airport.
    if (_airport?.airportId != airport?.airportId) {
      // ignore: invalid_use_of_protected_member
      setState(() => _airport = airport);
    }
    final found = airport;
    if (found == null) return;
    if (_airportOffered == found.airportId) return;
    _airportOffered = found.airportId;
    // Opened at a terminal the rider already picked (Plan your ride): it
    // shows as the pickup ("ARN · Terminal 5"); no second ask.
    if (AirportPlaceMemory.pointIdAt(at.latitude, at.longitude) != null) {
      return;
    }
    final near = found.nearest(GeoPoint(at.latitude, at.longitude));
    final point = await Navigator.of(context).push<AirportPoint>(
      MaterialPageRoute(
        builder: (_) =>
            AirportTerminalPage(airport: found, initialPointId: near.pointId),
      ),
    );
    if (point == null || !mounted) return;
    await _glideTo(
      LatLng(point.at.latitude, point.at.longitude),
      address: '${found.labelOf(point)}, ${found.name}',
    );
  }
}
