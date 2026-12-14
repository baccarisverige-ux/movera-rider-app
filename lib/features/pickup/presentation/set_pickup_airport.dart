part of 'set_pickup_page.dart';

/// AIRPORT-TERMINAL (owner 2026-12-14, contract v0.18.224): the pin comes to
/// rest at an enabled airport: the airport screen opens (once per airport)
/// and the chosen terminal point becomes the pickup.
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
    if (airport == null || !mounted) return;
    if (_airportOffered == airport.airportId) return;
    _airportOffered = airport.airportId;
    final near = airport.nearest(GeoPoint(at.latitude, at.longitude));
    final point = await Navigator.of(context).push<AirportPoint>(
      MaterialPageRoute(
        builder: (_) => AirportTerminalPage(
          airport: airport!,
          initialPointId: near.pointId,
        ),
      ),
    );
    if (point == null || !mounted) return;
    await _glideTo(
      LatLng(point.at.latitude, point.at.longitude),
      address: '${airport.labelOf(point)}, ${airport.name}',
    );
  }
}
