import 'package:movera_rider/l10n/l10n.dart';

final _postcodeLikeToken = RegExp(r'^\d{3,}(\s?\d{2})?$');

/// Shortens a comma-separated place/address string to its first two
/// meaningful parts, dropping postcode-like numeric tokens (e.g. "123 45").
/// Falls back to the trimmed input when nothing survives the filter.
String shortenPlace(String raw) {
  final clean = L10n.place(raw.trim());
  if (clean.isEmpty) return clean;
  final parts = clean
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .where((part) => !_postcodeLikeToken.hasMatch(part))
      .toList();
  if (parts.isEmpty) return clean;
  if (parts.length == 1) return parts.first;
  return '${parts[0]}, ${parts[1]}';
}

/// A postcode at the start of a part, with the town behind it: Sweden
/// "151 62", "15162" or "SE-151 62", France "69002" or "F-69002".
final _postcodeAndTown = RegExp(
  r'^(?:(?:SE|S|FR|F)-?\s?)?(?:\d{3}\s?\d{2})\s+(?=\p{L})',
  unicode: true,
);
const _countries = {
  'sweden',
  'sverige',
  'suède',
  'france',
  'frankrike',
  'se',
  'fr',
};

/// [shortenPlace] without the postcode, only to show (owner 2026-12-23,
/// decision 296): "Klockarvägen 37, Södertälje". The postcode is only taken
/// where it stands before the town: in the last part (a country may follow),
/// never in the first one, so a house number, a street number of five digits
/// or a name with digits stays.
String placeWithoutPostcode(String raw) {
  final parts = [for (final part in raw.split(',')) part.trim()]
    ..removeWhere((part) => part.isEmpty);
  var town = parts.length - 1;
  if (town > 0 && _countries.contains(parts[town].toLowerCase())) town--;
  if (town < 1) return shortenPlace(raw);
  parts[town] = parts[town].replaceFirst(_postcodeAndTown, '');
  return shortenPlace(parts.join(', '));
}

/// UI-08: the stops of a route in one short line, "via Odenplan · KTH", so
/// the rider can see them on every booking step. Null without stops.
String? viaStopsLine(Iterable<String> stops) {
  final names = [
    for (final stop in stops)
      if (stop.trim().isNotEmpty) shortenPlace(stop).split(',').first.trim(),
  ];
  if (names.isEmpty) return null;
  return 'via ${names.join(' · ')}';
}
