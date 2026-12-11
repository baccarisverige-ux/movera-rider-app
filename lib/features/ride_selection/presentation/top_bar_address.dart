// CHOOSE-RIDE-REDESIGN point 1 (Rules/plan/CHOOSE-RIDE-REDESIGN-PLAN.md):
// the Choose a ride top bar shows street + number + city (+ country when
// the address has one), never the postcode.

/// A postcode at the start or end of an address part: Sweden "211 34",
/// France "75001", Tunisia "1000".
final RegExp _leadingPostcode = RegExp(r'^(\d{3}\s\d{2}|\d{4,5})\s+');
final RegExp _trailingPostcode = RegExp(r'\s+(\d{3}\s\d{2}|\d{4,5})$');
final RegExp _onlyPostcode = RegExp(r'^(\d{3}\s?\d{2}|\d{4,5})$');

/// [address] without its postcode. The first part (street + number) is
/// kept as it is, unless it is only a postcode; later parts lose a leading
/// or trailing postcode, and a part that was only a postcode is dropped.
/// Spaces and empty parts are tidied; an empty result gives back the
/// trimmed input.
String formatTopBarAddress(String address) {
  final parts = address
      .split(',')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  final out = <String>[];
  for (var i = 0; i < parts.length; i++) {
    var part = parts[i];
    if (_onlyPostcode.hasMatch(part)) continue;
    if (i > 0) {
      part = part
          .replaceFirst(_leadingPostcode, '')
          .replaceFirst(_trailingPostcode, '')
          .trim();
    }
    if (part.isNotEmpty) out.add(part);
  }
  return out.isEmpty ? address.trim() : out.join(', ');
}
