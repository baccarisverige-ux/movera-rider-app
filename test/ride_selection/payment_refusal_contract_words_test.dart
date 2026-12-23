// Server refusals the rider read as a general sentence although the
// contract gives them their own words: POST /trips refused with
// payment_method_not_for_business (appPaymentMethods.errorTexts) or
// payment_method_required (cardPayments.errorTexts) showed "not available".
// The box now says the contract's words, character for character.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/application/payment_refusal.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

void main() {
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  Map<String, dynamic> words(String block, String reason) =>
      ((contract[block] as Map)['errorTexts'] as Map)[reason]
          as Map<String, dynamic>;

  for (final (block, reason) in [
    ('appPaymentMethods', 'payment_method_not_for_business'),
    ('cardPayments', 'payment_method_required'),
  ]) {
    for (final lang in ['en', 'sv', 'fr']) {
      test('$reason ($lang): the contract\'s words', () {
        final l10n = lookupAppLocalizations(Locale(lang));
        expect(
          PaymentRefusal.text(l10n, reason, payInCarOffered: true),
          words(block, reason)[lang],
        );
      });
    }
  }
}
