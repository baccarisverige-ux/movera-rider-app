import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// Contract 0.18.252 (3), cardPayments.switchDeclined: a card refused on a
/// payment change (402 payment_declined) shows errorTexts.payment_declined
/// and then "Your ride keeps its payment method." A refused booking or
/// raise is no payment change: its words stay as they are.
void main() {
  final cards =
      (jsonDecode(File('contracts/contract.json').readAsStringSync())
              as Map<String, dynamic>)['cardPayments']
          as Map;
  final declined = (cards['errorTexts'] as Map)['payment_declined'] as Map;
  final keeps = cards['switchDeclined'] as Map;

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: the declined words, then the ride keeps its method', () {
      final l10n = lookupAppLocalizations(Locale(lang));
      expect(
        const PaymentSwitchException(
          PaymentSwitchFailure.declined,
        ).message(l10n),
        '${declined[lang]} ${keeps[lang]}',
      );
      // The declined words alone, as a booking or a raise says them.
      expect(l10n.paymentSwitchDeclined, declined[lang]);
    });
  }
}
