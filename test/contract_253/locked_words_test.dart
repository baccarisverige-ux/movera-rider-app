import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// Contract 0.18.253 (4), question 16: the words of payment_method_locked
/// name every method paid in the app (cardPayments.errorTexts).
void main() {
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  final words =
      ((contract['cardPayments'] as Map)['errorTexts']
              as Map)['payment_method_locked']
          as Map;

  for (final lang in ['en', 'sv', 'fr']) {
    test(
      '$lang: a refused switch of a locked ride says the contract words',
      () {
        final l10n = lookupAppLocalizations(Locale(lang));
        expect(
          const PaymentSwitchException(
            PaymentSwitchFailure.locked,
          ).message(l10n),
          words[lang],
        );
      },
    );
  }
}
