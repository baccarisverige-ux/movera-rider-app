import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';

/// AIRPORT-TERMINAL (contract v0.18.224): `GET /api/v1/rider/airports`
/// (the enabled airports, for the search "Airport" tag and the Set pickup
/// check) and `GET /api/v1/rider/airports/{airportId}` (its points and
/// airlines). Kept for 5 minutes (the server's cache time); a failed read is
/// "no airport" (the screens then behave exactly as before).
class AirportRepository {
  AirportRepository({
    required Future<Map<String, dynamic>> Function(String path) get,
    DateTime Function()? clock,
  }) : _get = get,
       _clock = clock ?? DateTime.now;

  final Future<Map<String, dynamic>> Function(String path) _get;
  final DateTime Function() _clock;
  static const keep = Duration(minutes: 5);

  /// Bug (TestFlight 125, 2026-12-14): the app's base URL is the host only,
  /// so the path carries /api/v1 like every other route (it was missing:
  /// 404 on the phone, read as "no airports").
  static const path = '/api/v1/rider/airports';

  /// Tests only: each read waits for this first (a slow server).
  @visibleForTesting
  static Future<void> Function()? debugBeforeRead;

  Future<Map<String, dynamic>> _read(String at) async {
    await debugBeforeRead?.call();
    return _get(at);
  }

  List<AirportPickup>? _list;
  DateTime? _listAt;
  final Map<String, (AirportPickup, DateTime)> _full = {};
  int _refusals = AirportPlaceMemory.refusals;

  /// A terminal was refused since the last read: nothing kept is used any
  /// more (not even after a failed read).
  void _dropRefused() {
    if (_refusals == AirportPlaceMemory.refusals) return;
    _refusals = AirportPlaceMemory.refusals;
    _list = null;
    _listAt = null;
    _full.clear();
  }

  /// The enabled airports (summary: no points), cached.
  Future<List<AirportPickup>> enabled() async {
    _dropRefused();
    final at = _listAt;
    if (_list != null && at != null && _clock().difference(at) < keep) {
      return _list!;
    }
    final refusals = _refusals;
    try {
      final body = await _read(path);
      final items = body['items'];
      final got = [
        if (items is List)
          for (final raw in items) ?AirportPickup.fromJson(raw),
      ];
      // An answer asked before a refusal is shown once, never kept.
      if (refusals == AirportPlaceMemory.refusals) {
        _list = got;
        _listAt = _clock();
      }
      return got;
    } catch (_) {
      return _list ?? const [];
    }
  }

  /// The cached list only (no wait): for a synchronous row check.
  List<AirportPickup> get known => _list ?? const [];

  /// One airport with its points and airlines; null when it has none.
  Future<AirportPickup?> airport(String airportId) async {
    _dropRefused();
    final refusals = _refusals;
    final hit = _full[airportId];
    if (hit != null && _clock().difference(hit.$2) < keep) return hit.$1;
    try {
      final got = AirportPickup.fromJson(
        await _read('$path/${Uri.encodeComponent(airportId)}'),
      );
      if (got == null || got.points.isEmpty) return null;
      if (refusals == AirportPlaceMemory.refusals) {
        _full[airportId] = (got, _clock());
      }
      return got;
    } catch (_) {
      return hit?.$1;
    }
  }

  /// The enabled airport whose radius holds [lat]/[lng], with its points.
  Future<AirportPickup?> at(double lat, double lng) async {
    for (final a in await enabled()) {
      if (metersBetween(a.center, GeoPoint(lat, lng)) <= a.radiusMeters) {
        return airport(a.airportId);
      }
    }
    return null;
  }
}
