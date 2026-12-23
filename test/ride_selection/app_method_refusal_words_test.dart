import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/application/payment_refusal.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// Point 25, rider half (H2 #11): a Business ride booked with Klarna is
/// refused (400 payment_method_not_for_business, contract
/// appPaymentMethods.errors). The rider reads the contract's own words, not
/// the general "not available".
void main() {
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync()) as Map;
  final texts =
      ((contract['appPaymentMethods'] as Map)['errorTexts']
              as Map)['payment_method_not_for_business']
          as Map;

  for (final lang in ['en', 'sv', 'fr']) {
    final l10n = lookupAppLocalizations(Locale(lang));

    test('$lang: Klarna refused for a Business ride says why', () {
      const reason = 'payment_method_not_for_business';
      expect(PaymentRefusal.opensPaymentChoice(reason), isTrue);
      for (final offered in [true, false]) {
        expect(
          PaymentRefusal.text(l10n, reason, payInCarOffered: offered),
          texts[lang],
        );
      }
    });
  }
}
