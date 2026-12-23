// L-SMALL-WORDS (rider half): in French a colon has a no-break space
// before it, so ":" never starts a line (95fdf38e repaired 60 places;
// eight later texts came back with an ordinary space). Every French text
// is read; an ordinary space or a line start before ":" fails it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every French colon has a no-break space before it', () {
    final fr =
        jsonDecode(File('lib/l10n/app_fr.arb').readAsStringSync())
            as Map<String, dynamic>;
    final bad = <String>[];
    for (final MapEntry(:key, :value) in fr.entries) {
      if (key.startsWith('@') || value is! String) continue;
      for (final m in RegExp(r' :').allMatches(value)) {
        bad.add('$key: "${value.substring(0, m.end)}"');
      }
    }
    expect(bad, isEmpty);
  });
}
