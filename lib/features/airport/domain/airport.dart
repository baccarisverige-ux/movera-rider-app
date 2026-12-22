import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/domain/place_suggestion.dart';

/// AIRPORT-TERMINAL (contract v0.18.224, `contract.json#airportPickup`, owner
/// 2026-12-14): an airport's allowed pickup points (terminals) and airlines.

class AirportPoint {
  const AirportPoint({
    required this.pointId,
    required this.label,
    required this.at,
    this.walkNote = '',
    this.sortOrder = 0,
  });

  final String pointId;

  /// "Terminal 2F", "Terminals 2 & 3".
  final String label;
  final GeoPoint at;
  final String walkNote;
  final int sortOrder;

  static AirportPoint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['pointId'], label = raw['label'];
    final lat = raw['lat'], lng = raw['lng'];
    if (id is! String || label is! String || lat is! num || lng is! num) {
      return null;
    }
    return AirportPoint(
      pointId: id,
      label: label,
      at: GeoPoint(lat.toDouble(), lng.toDouble()),
      walkNote: raw['walkNote'] is String ? raw['walkNote'] as String : '',
      sortOrder: raw['sortOrder'] is num
          ? (raw['sortOrder'] as num).toInt()
          : 0,
    );
  }
}

/// The initials circle's colours: screen colours only, never a real logo.
enum AirlineTone {
  black(Color(0xFF000000), Color(0xFFFFFFFF)),
  blue(Color(0xFF3D72EE), Color(0xFFFFFFFF)),
  lightBlue(Color(0xFF6E97F2), Color(0xFFFFFFFF)),
  darkBlue(Color(0xFF2A5BD7), Color(0xFFFFFFFF)),
  grey(Color(0xFF6B7280), Color(0xFFFFFFFF)),
  nearBlack(Color(0xFF1D252C), Color(0xFFFFFFFF)),
  lightGrey(Color(0xFFF1F3F5), Color(0xFF000000)),
  white(Color(0xFFFFFFFF), Color(0xFF000000), border: Color(0xFFE5E7EB));

  const AirlineTone(this.fill, this.text, {this.border});
  final Color fill;
  final Color text;
  final Color? border;

  static AirlineTone fromWire(Object? raw) =>
      AirlineTone.values.firstWhere((t) => t.name == raw, orElse: () => grey);
}

class AirportAirline {
  const AirportAirline({
    required this.airlineId,
    required this.name,
    required this.initials,
    required this.tone,
    required this.pointIds,
    this.popular = false,
  });

  final String airlineId;
  final String name;
  final String initials;
  final AirlineTone tone;
  final List<String> pointIds;
  final bool popular;

  static AirportAirline? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['airlineId'], name = raw['name'], ini = raw['initials'];
    final points = raw['pointIds'];
    if (id is! String || name is! String || ini is! String || points is! List) {
      return null;
    }
    final ids = points.whereType<String>().toList();
    if (ids.isEmpty) return null;
    return AirportAirline(
      airlineId: id,
      name: name,
      initials: ini,
      tone: AirlineTone.fromWire(raw['tone']),
      pointIds: ids,
      popular: raw['popular'] == true,
    );
  }
}

class AirportPickup {
  const AirportPickup({
    required this.airportId,
    required this.code,
    required this.name,
    required this.city,
    required this.center,
    required this.radiusMeters,
    required this.points,
    this.airlines = const [],
  });

  final String airportId;
  final String code;
  final String name;
  final String city;
  final GeoPoint center;
  final double radiusMeters;

  /// In wheel order.
  final List<AirportPoint> points;
  final List<AirportAirline> airlines;

  /// "Charles de Gaulle (CDG)".
  String get title => '$name ($code)';

  bool contains(GeoPoint at) => metersBetween(center, at) <= radiusMeters;

  AirportPoint? point(String id) {
    for (final p in points) {
      if (p.pointId == id) return p;
    }
    return null;
  }

  /// The allowed point nearest to [at] (the pin snaps to it).
  AirportPoint nearest(GeoPoint at) {
    var best = points.first;
    var bestM = double.infinity;
    for (final p in points) {
      final m = metersBetween(p.at, at);
      if (m < bestM) {
        best = p;
        bestM = m;
      }
    }
    return best;
  }

  /// "CDG · Terminal 2F", as the server writes it.
  String labelOf(AirportPoint p) => '$code · ${p.label}';

  static AirportPickup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['airportId'], code = raw['code'], name = raw['name'];
    final center = raw['center'];
    if (id is! String || code is! String || name is! String || center is! Map) {
      return null;
    }
    final lat = center['lat'], lng = center['lng'];
    if (lat is! num || lng is! num) return null;
    final points = [
      for (final p in (raw['points'] as List? ?? const []))
        ?AirportPoint.fromJson(p),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final airlines = [
      for (final a in (raw['airlines'] as List? ?? const []))
        ?AirportAirline.fromJson(a),
    ];
    return AirportPickup(
      airportId: id,
      code: code,
      name: name,
      city: raw['city'] is String ? raw['city'] as String : '',
      center: GeoPoint(lat.toDouble(), lng.toDouble()),
      radiusMeters: raw['radiusMeters'] is num
          ? (raw['radiusMeters'] as num).toDouble()
          : 2000,
      points: points,
      airlines: airlines,
    );
  }
}

double metersBetween(GeoPoint a, GeoPoint b) {
  const r = 6371008.8;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(h.toDouble())));
}

/// Words that make a search result "the airport" (with its place inside an
/// enabled airport's radius).
const _airportWords = ['airport', 'flygplats', 'aeroport', 'aeroporto'];

/// [text] has an airport word ("airport", "flygplats", ...): the only
/// pointless rows that can be an airport, so a tap on any other place never
/// waits for the airport list.
bool namesAnAirport(String text) =>
    _airportWords.any(foldForSearch(text).contains);

/// Whether a search row is an airport result.
///
/// With a point: it lies inside the airport's radius and its text names an
/// airport (or the airport itself).
///
/// Bug (owner, TestFlight 125, 2026-12-14): Google autocomplete rows carry
/// no coordinates (the server sends title, subtitle and placeId only), so
/// "Arlanda Airport (ARN)" never matched. Without a point the text alone
/// decides, and more strictly: an airport word AND the airport's code or
/// name ("Arlanda Express", "Arlanda" and "Arlandastad" stay places).
AirportPickup? airportOfResult(
  List<AirportPickup> airports,
  String title,
  String subtitle,
  GeoPoint? point,
) {
  final text = foldForSearch('$title $subtitle');
  final airportWord = _airportWords.any(text.contains);
  for (final a in airports) {
    final code = RegExp(
      '\\b${RegExp.escape(a.code.toLowerCase())}\\b',
    ).hasMatch(text);
    if (point == null) {
      if (airportWord && (code || _namesAirport(text, a))) return a;
      continue;
    }
    if (!a.contains(point)) continue;
    if (airportWord || text.contains(foldForSearch(a.name)) || code) {
      return a;
    }
  }
  return null;
}

/// [text] (folded) holds the airport's name, or the name without its city
/// ("Stockholm Arlanda" -> "arlanda", "Paris Orly" -> "orly"), as a word.
bool _namesAirport(String text, AirportPickup a) {
  final name = foldForSearch(a.name).trim();
  final city = foldForSearch(a.city).trim();
  final short = city.isEmpty
      ? name
      : name.replaceAll(RegExp('\\b${RegExp.escape(city)}\\b'), '').trim();
  bool word(String w) =>
      w.isNotEmpty && RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(text);
  return word(name) || word(short.replaceAll(RegExp(r'\s+'), ' '));
}

/// A label of a chosen terminal, as [AirportPickup.labelOf] writes it
/// ("ARN · Terminal 5, Stockholm Arlanda"): never geocoded again.
bool isAirportTerminalLabel(String text) =>
    RegExp(r'^[A-Z]{3} · ').hasMatch(text.trim());

/// The airport points the rider picked, by their exact coordinates, so the
/// booking can send `Place.airportPointId` without threading it through every
/// screen: a place sent at exactly a remembered point carries its id.
class AirportPlaceMemory {
  AirportPlaceMemory._();

  static final Map<String, String> _byPoint = {};

  static String _key(double lat, double lng) =>
      '${lat.toStringAsFixed(7)},${lng.toStringAsFixed(7)}';

  static void remember(AirportPoint point) =>
      _byPoint[_key(point.at.latitude, point.at.longitude)] = point.pointId;

  /// The point id of a place sent at exactly a picked point, else null.
  static String? pointIdAt(double lat, double lng) => _byPoint[_key(lat, lng)];

  /// Counts the points the server did not take any more: an airport read
  /// before the last of them is read again (AirportRepository).
  static int refusals = 0;

  /// The server refused the terminal of [places] (`Place` maps, 400
  /// airport_point_invalid): their picked points are forgotten, so the next
  /// request goes without them, and the terminals are read again.
  static void forgetIn(Iterable<Object?> places) {
    refusals += 1;
    for (final place in places) {
      if (place is! Map || place['airportPointId'] == null) continue;
      final lat = place['lat'], lng = place['lng'];
      if (lat is num && lng is num) {
        _byPoint.remove(_key(lat.toDouble(), lng.toDouble()));
      }
    }
  }

  static void clear() => _byPoint.clear();
}
