import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'receipt_discount_line_test.dart' as receipt;

/// Lane B job 1 (Rules plan/LANE-B-JOB1-STEPS-S2.md R-5, B7 + round 3 fix 1):
/// with `money.moveraCredit.enabled` OFF (the server's country switch, which
/// fixes the credit on the trip) the receipt is exactly today's: the rider
/// paid the full fare in the car, no Movera lines. Same for a discount the
/// rider pays (no `paidBy`), a card trip without one, an older server (no fareLines).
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
    // With a Movera line a card ride shows it (owner 2026-12-22, plan job 3):
    // test/promotions/card_promotion_shown_test.dart.
    'card trip': receipt.receiptBody(method: 'card', cash: 0, discount: 0),
    'no discount': receipt.receiptBody(discount: 0, cash: 15000),
    'older server (no fareLines)': {...receipt.receiptBody(cash: 15000)}
      ..remove('fareLines'),
  };

  /// Every widget of the receipt with its text and style, in order.
  List<String> screen(WidgetTester tester) => [
    for (final widget in tester.widgetList(
      find.descendant(
        of: find.byType(ServerReceiptLines),
        matching: find.byWidgetPredicate((_) => true),
      ),
    ))
      widget is Text
          ? 'Text(${widget.data}, ${widget.key}, ${widget.style})'
          : '${widget.runtimeType}(${widget.key})',
  ];

  testWidgets('switch OFF: the whole receipt is widget for widget the one '
      'of a server that knows no Movera credit (today)', (tester) async {
    // Today's wire: no `paidBy`, no Movera line, the rider paid the fare.
    final today = receipt.receiptBody(discount: 0, cash: 15000)
      ..['tip'] = {
        'amount': {'amountMinor': 1000, 'currency': 'SEK'},
        'method': 'cash',
      };
    await receipt.pumpLines(tester, today);
    final before = screen(tester);
    expect(before.where((w) => w.startsWith('Text(')), isNotEmpty);

    await tester.pumpWidget(const SizedBox());
    final off = receipt.receiptBody(cash: 15000)..['tip'] = today['tip'];
    await receipt.pumpLines(tester, off);
    expect(screen(tester), before);
  });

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
