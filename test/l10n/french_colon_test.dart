import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L-SMALL-WORDS: French writes a no-break space before ":", so the colon
/// never starts a line of its own. Eight texts keep the plain space: their
/// own tests pin them letter by letter, six as the contract writes them.
void main() {
  test('no French text has a plain space before ":"', () {
    final arb =
        jsonDecode(File('lib/l10n/app_fr.arb').readAsStringSync())
            as Map<String, dynamic>;
    final plain = [
      for (final MapEntry(:key, :value) in arb.entries)
        if (!key.startsWith('@') && '$value'.contains(' :')) key,
    ];
    expect(
      plain,
      unorderedEquals([
        'waitingPausedDriverAway',
        'stopWaitingPausedDriverAway',
        'termsBookedNoShow',
        'termsBookedCancelAfterArrived',
        'cancelledNoShowFee',
        'g7StopPrice',
        'phoneCountryCode',
        'tipCustomAmountLabel',
      ]),
    );
  });
}
