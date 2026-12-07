// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: the stops lookup and its notice.
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideStops on _SelectRideState {
  /// The stops the rider typed on Plan your ride, with their map points;
  /// an address that cannot be found is left out rather than blocking the
  /// booking — and the rider is told (UI-04), never silently.
  Future<List<RouteStop>> _locateStops() async {
    final located = <RouteStop>[];
    final notFound = <String>[];
    final failed = <String>[];
    for (var i = 0; i < widget.stops.length; i++) {
      final clean = widget.stops[i].trim();
      if (clean.isEmpty) continue;
      final point = i < widget.stopPoints.length ? widget.stopPoints[i] : null;
      if (point != null) {
        located.add(
          RouteStop(
            address: clean,
            latitude: point.latitude,
            longitude: point.longitude,
          ),
        );
        continue;
      }
      try {
        final found = await (widget.geocoding ?? AppScope.instance.geocoding)
            .forward(clean);
        if (found == null) {
          notFound.add(clean);
          continue;
        }
        located.add(
          RouteStop(
            address: clean,
            latitude: found.point.latitude,
            longitude: found.point.longitude,
          ),
        );
      } catch (_) {
        // Left out of this price; the rider can try the lookup again.
        failed.add(clean);
      }
    }
    if (mounted) {
      setState(() {
        _locatedStops = List.unmodifiable(located);
        // A14: the line goes through the stops, by road once it answers.
        if (located.isNotEmpty) _roadRoutePoints = null;
        _stopsNotice = _stopsLeftOutNotice(notFound: notFound, failed: failed);
        _stopsRetry = failed.isNotEmpty;
      });
      if (located.isNotEmpty) unawaited(_refreshRoadRoute());
    }
    return located;
  }

  static String? _stopsLeftOutNotice({
    required List<String> notFound,
    required List<String> failed,
  }) {
    String quoted(List<String> stops) =>
        stops.map((stop) => '“${shortenPlace(stop)}”').join(', ');
    if (failed.isNotEmpty) {
      return L10n.current.stopLookupFailed(quoted(failed));
    }
    if (notFound.isNotEmpty) {
      return L10n.current.stopNotFound(quoted(notFound));
    }
    return null;
  }

  void _retryStops() {
    setState(() {
      _stopsNotice = null;
      _stopsRetry = false;
    });
    // Look the stops up again and price the new route.
    _stopsLookup = null;
    unawaited(_loadQuotes());
  }
}
