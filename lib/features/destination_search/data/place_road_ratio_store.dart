import 'dart:convert';

import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/destination_search/domain/approx_road_km.dart';

/// Plan your ride step 5c (Fable 2026-12-06): per drop-off address, what
/// Choose your ride last priced (road metres, straight metres, start), so
/// the Plan your ride rows show an approximate road km with no new network
/// call. Written only from quotes of a trip with no stops. Per-user: the
/// sign-out / deletion wipe removes it ([prefsKey] starts with `movera_`).
class PlaceRoadRatioStore {
  PlaceRoadRatioStore._();

  static final shared = PlaceRoadRatioStore._();

  static const prefsKey = 'movera_place_road_ratio_v1';
  static const maxEntries = 50;

  /// Oldest first (insertion order).
  final Map<String, PlaceRoad> _entries = {};
  bool _loaded = false;
  int _generation = 0;

  /// Same style as the recent points' key, case-free.
  static String keyOf(String address) => address.trim().toLowerCase();

  PlaceRoad? entryFor(String address) => _entries[keyOf(address)];

  /// Reads the saved entries once (no-op when already in memory).
  Future<void> load() async {
    if (_loaded) return;
    final generation = _generation;
    final raw = (await PreferencesStore.load()).getString(prefsKey);
    if (_loaded || generation != _generation) return;
    _loaded = true;
    if (raw == null) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final item in list) {
        if (item is! Map) continue;
        final (a, road, straight, lat, lng) = (
          item['a'],
          item['r'],
          item['s'],
          item['lat'],
          item['lng'],
        );
        if (a is! String || road is! int || straight is! int) continue;
        if (lat is! num || lng is! num) continue;
        _entries.putIfAbsent(
          a,
          () => PlaceRoad(
            roadMeters: road,
            straightMeters: straight,
            from: GeoPoint(lat.toDouble(), lng.toDouble()),
          ),
        );
      }
    } on FormatException {
      return;
    }
  }

  /// Keeps what a quote priced; a later one for the same address
  /// overwrites it and becomes the newest. At most [maxEntries].
  Future<void> record({
    required String address,
    required GeoPoint from,
    required GeoPoint to,
    required int roadMeters,
  }) async {
    final key = keyOf(address);
    if (key.isEmpty || roadMeters <= 0) return;
    await load();
    _entries.remove(key);
    _entries[key] = PlaceRoad(
      roadMeters: roadMeters,
      straightMeters: straightMetersBetween(from, to).round(),
      from: from,
    );
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    final generation = _generation;
    final prefs = await PreferencesStore.load();
    if (generation != _generation) return;
    await prefs.setString(
      prefsKey,
      jsonEncode([
        for (final MapEntry(:key, :value) in _entries.entries)
          {
            'a': key,
            'r': value.roadMeters,
            's': value.straightMeters,
            'lat': value.from.latitude,
            'lng': value.from.longitude,
          },
      ]),
    );
  }

  /// Sign-out / deletion: nothing of this rider stays in memory.
  void clearMemory() {
    _generation += 1;
    _entries.clear();
    _loaded = false;
  }
}
