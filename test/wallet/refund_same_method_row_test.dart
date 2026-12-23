// L-REFUND-SAME-METHOD, rider part ("to check: session E, the refund rows
// in Wallet name the same method"). Contract v0.18.258
// cardPayments.refundDestinationCardRow.method: RiderRefund.paymentMethod
// apple_pay / google_pay names that wallet in the card refund row (the
// contract's words, {method} never translated); card, absent or any other
// value keeps today's words. Checked against the copied contract, in the
// three languages, from the wire to the row.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/card_refund_row.dart';
import 'package:movera_rider/features/wallet/domain/rider_refund.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

Map<String, Object?> _wire(String? method) => {
  'refundId': 'rf_1',
  'tripId': 'trp_1',
  'amount': {'amountMinor': 12500, 'currency': 'SEK'},
  'reason': 'driver_no_show',
  'status': 'refunded',
  'destination': 'card',
  'cardRefund': {
    'state': 'sent',
    'amount': {'amountMinor': 12500, 'currency': 'SEK'},
  },
  'paymentMethod': ?method,
};

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  final rule =
      ((jsonDecode(File('contracts/contract.json').readAsStringSync())
                  as Map)['cardPayments']
              as Map)['refundDestinationCardRow']['method']
          as Map;
  final names = (rule['names'] as Map).cast<String, String>();
  final titles = (rule['title'] as Map).cast<String, String>();

  Future<String> row(WidgetTester tester, String lang, String? method) async {
    L10n.use(lang);
    addTearDown(() => L10n.use('en'));
    final refund = RiderRefund.fromWire(_wire(method))!;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CardRefundRow(
            amount: refund.cardAmount,
            methodName: refund.paidWithName,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final texts = find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data);
    return texts.whereType<String>().join(' | ');
  }

  test('the contract names exactly Apple Pay and Google Pay', () {
    expect(names, {'apple_pay': 'Apple Pay', 'google_pay': 'Google Pay'});
  });

  for (final lang in ['en', 'sv', 'fr']) {
    for (final method in ['apple_pay', 'google_pay']) {
      testWidgets('$lang, paid with $method: the row names ${names[method]} '
          'in the contract\'s words', (tester) async {
        final shown = await row(tester, lang, method);
        final amount = formatMoneyFull(
          RiderRefund.fromWire(_wire(method))!.cardAmount,
        );
        expect(
          shown,
          contains(
            titles[lang]!
                .replaceAll('{amount}', amount)
                .replaceAll('{method}', names[method]!),
          ),
        );
      });
    }
    for (final method in [null, 'card', 'klarna', 'cash']) {
      testWidgets('$lang, paid with ${method ?? 'no field'}: today\'s card '
          'words, no wallet name', (tester) async {
        final shown = await row(tester, lang, method);
        final amount = formatMoneyFull(
          RiderRefund.fromWire(_wire(method))!.cardAmount,
        );
        expect(shown, contains(L10n.current.cardRefundRowTitle(amount)));
        expect(shown, isNot(contains('Apple Pay')));
        expect(shown, isNot(contains('Google Pay')));
      });
    }
  }
}
