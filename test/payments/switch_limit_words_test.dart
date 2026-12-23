import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// L-SWITCH-COUNT-FIRST (Fable 1: the count stays, the sentence changes):
/// a refused payment change (409 payment_switch_limit) says the contract's
/// words, with no number (cardPayments.errorTexts.payment_switch_limit).
/// Fail-before: "can be changed at most 3 times", which is not true from
/// Pay in the car.
void main() {
  tearDown(() => L10n.use('en'));

  final texts =
      (jsonDecode(File('contracts/contract.json').readAsStringSync())
              as Map)['cardPayments']['errorTexts']['payment_switch_limit']
          as Map;

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: the contract words, no number', () {
      L10n.use(lang);
      expect(L10n.current.paymentSwitchLimit, texts[lang]);
      expect(L10n.current.paymentSwitchLimit, isNot(contains('3')));
    });
  }
}
