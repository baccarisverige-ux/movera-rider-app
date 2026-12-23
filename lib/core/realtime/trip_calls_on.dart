import 'package:flutter/foundation.dart';

/// Contract 0.18.252 (1), inAppCalls.callsOn (L-CALLS-HIDDEN): optional
/// `TripProjection.callsOn`, the zone's CountryRules.calls.on, read each
/// time the server builds the projection (the trip read, the trip stream,
/// a command's answer). false: the call button is hidden on the ride
/// screens and at the top of the chat. Absent (an older server): as
/// before, the button is there.
///
/// Per trip, in memory only (like LegRouteHub): never in the saved ride.
abstract final class TripCallsOn {
  static final Set<String> _off = <String>{};

  /// Bumped on every change; the call buttons listen.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// Whether [tripId] may show the call button (an unknown trip may).
  static bool isOn(String? tripId) {
    final id = tripId?.trim();
    return id == null || id.isEmpty || !_off.contains(id);
  }

  /// Reads `callsOn` from a projection: the bare TripProjection,
  /// `{projection}` or the older `{ride}`. [missingKeeps]: a command's
  /// answer without the field changes nothing (L-CALLS-ON-REDRAW); a trip
  /// read or the trip stream without it means on (an older server).
  static void observe(Object? response, {bool missingKeeps = false}) {
    if (response is! Map) return;
    final trip = response['projection'] ?? response['ride'] ?? response;
    if (trip is! Map) return;
    final id = (trip['tripId'] ?? trip['rideId'] ?? trip['id'])
        ?.toString()
        .trim();
    if (id == null || id.isEmpty) return;
    if (missingKeeps && !trip.containsKey('callsOn')) return;
    final off = trip['callsOn'] == false;
    final changed = off ? _off.add(id) : _off.remove(id);
    if (changed) changes.value++;
  }

  @visibleForTesting
  static void clear() {
    _off.clear();
    changes.value++;
  }
}
