import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L-SMALL-WORDS: French writes a no-break space before ":", so the colon
/// never starts a line of its own. Two texts are the contract's, letter by
/// letter (`contract.json#autoArrive`, the c9 and c9b tests), and wait for it.
void main() {
  test('no French text has a plain space before ":"', () {
    final arb =
        jsonDecode(File('lib/l10n/app_fr.arb').readAsStringSync())
            as Map<String, dynamic>;
    final plain = [
      for (final MapEntry(:key, :value) in arb.entries)
        if (!key.startsWith('@') && '$value'.contains(' :')) key,
    ];
    expect(plain, ['waitingPausedDriverAway', 'stopWaitingPausedDriverAway']);
  });
}
