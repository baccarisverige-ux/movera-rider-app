import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'receipt_discount_line_test.dart' as receipt;

/// Lane B job 1 (Rules plan/LANE-B-JOB1-STEPS-S2.md R-5, B7 + round 3 fix 1):
/// with `money.moveraCredit.enabled` OFF (the server's country switch, which
/// fixes the credit on the trip) the receipt is exactly today's: the rider
/// paid the full fare in the car, no Movera lines. Same for a discount the
/// rider pays (no `paidBy`), a card trip, an older server (no fareLines).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));

  final cases = <String, Map<String, dynamic>>{
    // fixture switch_off_full_fare: the discount line is there, Movera paid
    // nothing, the rider paid 150 in the car.
    'switch OFF': receipt.receiptBody(cash: 15000),
    'rider-paid discount': receipt.receiptBody(
      total: 13500,
      cash: 13500,
      paidBy: null,
    ),
    'card trip': receipt.receiptBody(method: 'card', cash: 0),
    'no discount': receipt.receiptBody(discount: 0, cash: 15000),
    'older server (no fareLines)': {
      ...receipt.receiptBody(cash: 15000),
    }..remove('fareLines'),
  };

  for (final MapEntry(key: name, value: body) in cases.entries) {
    test('$name: no Movera credit on the receipt', () {
      expect(ServerReceipt.tryParse(body)!.moveraCredit, isNull);
    });

    testWidgets('$name: the receipt lines are today\'s', (tester) async {
      await receipt.pumpLines(tester, body);
      for (final key in [
        receipt.fullPriceKey,
        receipt.discountKey,
        receipt.walletKey,
        receipt.paidInCarKey,
        receipt.noteKey,
      ]) {
        expect(find.byKey(key), findsNothing, reason: '$name $key');
      }
    });
  }
}
