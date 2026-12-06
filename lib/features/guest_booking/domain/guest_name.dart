import 'package:movera_rider/features/guest_booking/domain/nfc_pairs.g.dart';

/// Guest booking (contract v0.18.205, `contract.json#guestBooking.nameRules`):
/// the name of the person riding when the account holder books for
/// someone else. The server checks it too; the app checks first so the
/// rider never sends a name the server would refuse.
abstract final class GuestName {
  static const minLength = 2;
  static const maxLength = 40;
  static const _apostrophes = {0x2019, 0x2018, 0x02BC};
  static final _allowed = RegExp(r"^[\p{L}\p{M} '\-]+$", unicode: true);
  static final _letter = RegExp(r'\p{L}', unicode: true);

  /// Absent or null = a ride for the account holder.
  static bool isAbsent(Object? value) => value == null;

  /// The stored (normalised) form of [value], or null when it is not a
  /// valid guest name (or absent).
  static String? normalise(Object? value) {
    if (value is! String) return null;
    final runes = <int>[];
    for (final r in _nfc(value.runes.toList())) {
      runes.add(_apostrophes.contains(r) ? 0x27 : r);
    }
    final text = String.fromCharCodes(
      runes,
    ).trim().replaceAll(RegExp(r' {2,}'), ' ');
    final length = text.runes.length;
    if (length < minLength || length > maxLength) return null;
    if (!_allowed.hasMatch(text)) return null;
    if (_letter.allMatches(text).length < 2) return null;
    return text;
  }

  static bool isValid(Object? value) => normalise(value) != null;

  /// First name and the optional last name as one name.
  static String join(String first, String last) =>
      [first.trim(), last.trim()].where((p) => p.isNotEmpty).join(' ');

  /// Canonical composition: a base followed by a mark that composes with
  /// it becomes one code point (keyboards send the precomposed form; a
  /// pasted decomposed name is composed here like the server does).
  static List<int> _nfc(List<int> input) {
    final out = <int>[];
    for (final r in input) {
      if (out.isNotEmpty) {
        final composite = nfcPairs[(out.last << 21) | r];
        if (composite != null) {
          out[out.length - 1] = composite;
          continue;
        }
      }
      out.add(r);
    }
    return out;
  }
}
