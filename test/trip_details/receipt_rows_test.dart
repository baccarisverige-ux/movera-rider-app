// L-RECEIPT-REFUND, L-RECEIPT-CREDIT, L-RECEIPT-OLD-DEBT: Trip Details and
// View receipt name the money given back, the wallet part and an old unpaid
// fee paid with this ride, from the server's receipt (contract
// finish.receipt.fields: refunded, walletPaid, debtIncluded).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'trip_details_test.dart' as page;

typedef Json = Map<String, dynamic>;

Json sek(int minor) => {'amountMinor': minor, 'currency': 'SEK'};

Json receipt([Json more = const {}]) => {
  ...page.receiptJson('trip_arlanda'),
  'total': sek(58900),
  'walletPaid': sek(0),
  'cashPaid': sek(0),
  'refunded': sek(0),
  'refunds': const <Object>[],
  ...more,
};

/// The money rows of the first card, "label|amount", top to bottom.
List<String> money(WidgetTester t) {
  final texts = [
    for (final x in t.widgetList<Text>(find.byType(Text)))
      (x.data ?? '').replaceAll('\u00A0', ' '),
  ];
  return [
    for (var i = 1; i < texts.length; i++)
      if (RegExp(r'^−?[\d ]+[.,]\d+ (kr|DT)$').hasMatch(texts[i]))
        '${texts[i - 1]}|${texts[i]}',
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));

  Future<List<String>> details(WidgetTester t, Json json) async {
    await page.pumpPage(
      t,
      page.testRide(),
      page.completedSource()..receipt = json,
    );
    return money(t);
  }

  /// Without the big total over the card.
  Future<List<String>> opened(WidgetTester t, Json json) async {
    await details(t, json);
    final open = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(open);
    await t.tap(open);
    await t.pumpAndSettle();
    return money(t).skip(1).toList();
  }

  testWidgets('nothing of it: both pages as before', (t) async {
    expect(await details(t, receipt()), ['Total|589,00 kr']);
    expect(await opened(t, receipt()), ['Ride|589,00 kr', 'Total|589,00 kr']);
  });

  for (final (language, ride, fee, total, wallet, back) in [
    ('en', 'Ride', 'Earlier unpaid fee', 'Total', 'Movera Wallet', 'Refunded'),
    ('sv', 'Resa', null, 'Totalt', 'Movera Plånbok', null),
    ('fr', 'Course', null, 'Total', 'Portefeuille Movera', null),
  ]) {
    testWidgets('$language: the old fee is in the total, the wallet part and '
        'the money back stand under it', (t) async {
      L10n.use(language);
      final json = receipt({
        'debtIncluded': sek(3500),
        'walletPaid': sek(6000),
        'refunded': sek(5000),
      });
      final rows = [
        '$ride|554,00 kr',
        '${fee ?? L10n.current.receiptDebtIncluded}|35,00 kr',
        '$total|589,00 kr',
        '$wallet|60,00 kr',
        '${back ?? L10n.current.receiptRefunded}|−50,00 kr',
      ];
      expect(await details(t, json), rows);
      expect(await opened(t, json), rows);
    });
  }

  testWidgets(
    'with the card part, a longer ride and a promotion: all adds up',
    (t) async {
      final json = receipt({
        'debtIncluded': sek(3500),
        'walletPaid': sek(6000),
        'cardPart': sek(50930),
        'fareLines': [
          {'code': 'distance', 'amount': sek(53400)},
          {'code': 'delay', 'amount': sek(2000)},
          {'code': 'outstanding_fee', 'amount': sek(3500)},
          {'code': 'discount', 'amount': sek(-1970), 'paidBy': 'movera'},
        ],
      });
      final rows = [
        'Ride|534,00 kr',
        'Longer ride|20,00 kr',
        'Earlier unpaid fee|35,00 kr',
        'Movera promotion|−19,70 kr',
        'Total|569,30 kr',
        'Movera Wallet|60,00 kr',
        'Card|509,30 kr',
      ];
      expect(await details(t, json), rows);
      expect(await opened(t, json), rows);
    },
  );

  testWidgets('in the car: wallet part and what the driver got', (t) async {
    final json = receipt({
      'paymentMethod': 'cash',
      'walletPaid': sek(6000),
      'cashPaid': sek(52900),
    });
    final rows = [
      'Total|589,00 kr',
      'Movera Wallet|60,00 kr',
      'Paid to driver|529,00 kr',
    ];
    expect(await details(t, json), rows);
    expect((await opened(t, json)).skip(1), rows);
    // The amounts do not add up: only the wallet part.
    json['cashPaid'] = sek(50000);
    expect(await details(t, json), rows.take(2));
  });

  testWidgets('a wallet ride names the wallet once', (t) async {
    final json = receipt({'paymentMethod': 'wallet', 'walletPaid': sek(58900)});
    expect(await details(t, json), ['Total|589,00 kr']);
  });

  testWidgets('an old fee that does not fit is left out', (t) async {
    for (final Object fee in [
      sek(0),
      sek(60000),
      {'amountMinor': 3500, 'currency': 'EUR'},
      3500,
    ]) {
      expect(await details(t, receipt({'debtIncluded': fee})), [
        'Total|589,00 kr',
      ], reason: '$fee');
    }
  });

  testWidgets('Tunis: three decimals', (t) async {
    Json dt(int minor) => {'amountMinor': minor, 'currency': 'TND'};
    final json = receipt({
      'total': dt(30000),
      'walletPaid': dt(0),
      'debtIncluded': dt(10000),
      'refunded': dt(1500),
    });
    expect(await opened(t, json), [
      'Ride|20.000 DT',
      'Earlier unpaid fee|10.000 DT',
      'Total|30.000 DT',
      'Refunded|−1.500 DT',
    ]);
  });

  testWidgets('the summary: the wallet part without the card part', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerReceiptLines(
            rideId: 'trip_arlanda',
            showTotal: true,
            loader: (_) async =>
                ServerReceipt.tryParse(receipt({'walletPaid': sek(6000)})),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(money(t), ['Total|589,00 kr', 'Movera Wallet|60,00 kr']);
  });
}
