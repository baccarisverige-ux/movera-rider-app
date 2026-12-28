part of 'set_pickup_page.dart';

/// AIRPORT-TERMINAL (owner 2026-12-14, contract v0.18.224): Set pickup opens
/// at, or the pin comes to rest at, an enabled airport: the airport screen
/// opens (once per airport), the chosen terminal point becomes the pickup
/// ("ARN · Terminal 5, Stockholm Arlanda"), and there is no 300 m circle.
/// How far the pin must move during a check to count as the rider's move,
/// not the native map's own first camera reports.
const double _airportDriftMeters = 50;

extension _SetPickupAirport on _SetPickupPageState {
  /// [from]: the point to check (Set pickup's opening pickup at first,
  /// else the pin).
  Future<void> _checkAirport({LatLng? from}) async {
    AirportRepository? repo;
    try {
      repo = widget.airports ?? AppScope.instance.airports;
    } catch (_) {
      return;
    }
    final at = from ?? _center;
    AirportPickup? airport;
    try {
      airport = await repo.at(at.latitude, at.longitude);
    } catch (_) {
      return;
    }
    // TestFlight 127 (phone only): the native map reports its first camera
    // moves (a hair, recomputed) while the points load; "any change" gave
    // up and nothing checked again. Only a real move (the rider dragged
    // the pin away) leaves this check to the next one.
    if (!mounted) return;
    if (setPickupCircleMeters(at, _center) > _airportDriftMeters) {
      return;
    }
    // Bug 3 (owner 2026-12-14): no 300 m circle at an airport.
    if (_airport?.airportId != airport?.airportId) {
      // Owner 2026-12-15: the pin left the airport (no circle there): the
      // 300 m circle starts at this place, with its own price.
      final left = _airport != null && airport == null;
      // ignore: invalid_use_of_protected_member
      setState(() {
        _airport = airport;
        if (left) _relockAt(at, _requoting || _requoteFailed ? null : _fare);
      });
      // Found only after the map had opened: an airport is seen from the
      // height it always was.
      if (airport != null && _zoomAsOpened) _zoomTo(SetPickupZoom.opened);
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
        builder: (_) => AirportTerminalPage(
          airport: found,
          initialPointId: near.pointId,
          // Owner 2026-12-15: the terminal is optional for a pickup.
          onUseCurrentLocation: () => unawaited(_useCurrentLocation()),
        ),
      ),
    );
    await _onAirportChoice(found, point);
  }

  /// The terminal chosen on the airport screen becomes the pickup.
  Future<void> _onAirportChoice(AirportPickup airport, Object? choice) async {
    if (!mounted) return;
    if (choice == _useLocationChoice) return _useCurrentLocation();
    if (choice is! AirportPoint) return;
    await _glideTo(
      LatLng(choice.at.latitude, choice.at.longitude),
      address: '${airport.labelOf(choice)}, ${airport.name}',
    );
  }

  /// Opened with [SetPickupPage.initialAirport]: the airport screen was
  /// pushed together with Set pickup ([_pushAirportAsk]); its answer comes
  /// here, and the check after the first frame asks nothing again.
  void _listenAirportAsk() {
    final ask = widget.airportAsk;
    final airport = widget.initialAirport;
    if (ask == null || airport == null) return;
    _airportOffered = airport.airportId;
    unawaited(ask.then((choice) => _onAirportChoice(airport, choice)));
  }

  /// Set pickup's My location (the button, and "Use current location" on
  /// the airport screen).
  Future<void> _useCurrentLocation() async {
    final at = _center;
    final result = await _pickup.currentPosition();
    if (!mounted) return;
    // rider-u134: the rider moved the pin while the fix was coming; a late
    // answer must not glide it away from there.
    if (result.position != null && (_moving || _isAwayFrom(at, _center))) {
      return;
    }
    final position = result.position;
    if (position == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.l10n.locationUnavailableMoveMap)),
      );
      return;
    }
    await _glideTo(position, here: true);
  }
}

/// "Use current location" on the airport screen opened with Set pickup.
const Object _useLocationChoice = #useCurrentLocation;

/// The airport screen to open with Set pickup at [airport], unless the
/// pickup is a terminal already chosen.
Completer<Object?>? _airportAskFor(AirportPickup? airport, LatLng at) {
  if (airport == null) return null;
  if (AirportPlaceMemory.pointIdAt(at.latitude, at.longitude) != null) {
    return null;
  }
  return Completer<Object?>();
}

/// Fable 2026-12-15: pushed in the same call as Set pickup and with the same
/// slide, so both arrive together and only the airport screen is seen
/// arriving (no normal Set pickup, no circle, before it).
/// ([SetPickupPage.initialAirport], [SetPickupPage.airportAsk].)
void _pushAirportAsk(
  BuildContext context,
  AirportPickup? airport,
  Completer<Object?>? ask,
  LatLng at,
) {
  if (airport == null || ask == null) return;
  final near = airport.nearest(GeoPoint(at.latitude, at.longitude));
  Navigator.of(context)
      .push<AirportPoint>(
        RightToLeftTransition<AirportPoint>(
          AirportTerminalPage(
            airport: airport,
            initialPointId: near.pointId,
            onUseCurrentLocation: () {
              if (!ask.isCompleted) ask.complete(_useLocationChoice);
            },
          ),
        ),
      )
      .then((point) {
        if (!ask.isCompleted) ask.complete(point);
      });
}
