import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Lane B job 1 (Rules plan/LANE-B-JOB1-STEPS-S2.md R-5, contract 0.18.209
/// `contract.json#moveraCredit`, tax labels `moveraCredit.labels`): a
/// pay-in-car receipt with a part paid by Movera is in the driver's name and
/// shows "Fare incl. VAT" (the full fare), "Movera promotion" −X, the wallet
/// part −Y on its own row (if any) and "Paid to driver" Z. Every amount is
/// the server's (`total`, `walletPaid`, `cashPaid`, the `discount` fare
/// line `paidBy: movera`); the app never works out a price or the credit.
Map<String, dynamic> _money(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

Map<String, dynamic> receiptBody({
  int total = 15000,
  int wallet = 0,
  int cash = 13500,
  int discount = 1500,
  String? paidBy = 'movera',
  String method = 'cash',
  bool endedEarly = false,
}) => {
  'tripId': 'trp_credit',
  'paymentMethod': method,
  'fareLines': [
    {'code': 'base', 'amount': _money(total)},
    if (discount > 0)
      {'code': 'discount', 'amount': _money(-discount), 'paidBy': ?paidBy},
  ],
  'total': _money(total),
  'walletPaid': _money(wallet),
  'cashPaid': _money(cash),
  'refunded': _money(0),
  'endedEarly': endedEarly,
};

const fullPriceKey = ValueKey('receipt-fare-incl-vat');
const discountKey = ValueKey('receipt-movera-promotion');
const walletKey = ValueKey('receipt-wallet-paid');
const paidInCarKey = ValueKey('receipt-paid-to-driver');
const noteKey = ValueKey('receipt-movera-note');

Future<void> pumpLines(WidgetTester tester, Map<String, dynamic> body) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ServerReceiptLines(
          rideId: 'trp_credit',
          loader: (_) async => ServerReceipt.tryParse(body),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// The texts of the label and the value of the receipt row [key].
List<String?> row(WidgetTester tester, Key key) => tester
    .widgetList<Text>(
      find.descendant(of: find.byKey(key), matching: find.byType(Text)),
    )
    .map((t) => t.data)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));

  // Fixtures are read as bytes: data, not source under test.
  Map<String, dynamic> fixture() =>
      jsonDecode(
            utf8.decode(
              File('test/movera_credit/movera_credit.json').readAsBytesSync(),
            ),
          )
          as Map<String, dynamic>;

  group('parse', () {
    test('the Movera part is the receipt\'s discount line paid by Movera '
        '(fixture discount_15_of_150: paid to driver 135, Movera 15)', () {
      final receipt = ServerReceipt.tryParse(receiptBody())!;
      expect(receipt.moveraCredit, const Money(1500, 'SEK'));
      expect(receipt.cashPaid, const Money(13500, 'SEK'));
      expect(receipt.total, const Money(15000, 'SEK'));
    });

    test('with a wallet part (fixture discount_with_wallet_part)', () {
      final receipt = ServerReceipt.tryParse(
        receiptBody(wallet: 2500, cash: 11000),
      )!;
      expect(receipt.moveraCredit, const Money(1500, 'SEK'));
      expect(receipt.walletPaid, const Money(2500, 'SEK'));
    });

    test('a credit capped at the cash (fixture credit_capped_at_cash): the '
        'server lowers the line to what Movera paid (10 of 15)', () {
      final receipt = ServerReceipt.tryParse(
        receiptBody(wallet: 14000, cash: 0, discount: 1000),
      )!;
      expect(receipt.moveraCredit, const Money(1000, 'SEK'));
    });

    test('the app never works the credit out: a Movera line that does not '
        'agree with cashPaid + walletPaid = total gives today\'s receipt', () {
      // The line still says 15 while the rider's rows leave only 10.
      final receipt = ServerReceipt.tryParse(
        receiptBody(wallet: 14000, cash: 0),
      )!;
      expect(receipt.moveraCredit, isNull);
    });

    test('cashPaid + walletPaid + moveraCredit = total to the minor unit', () {
      for (final body in [
        receiptBody(),
        receiptBody(wallet: 2500, cash: 11000),
        receiptBody(wallet: 14000, cash: 0, discount: 1000),
      ]) {
        final r = ServerReceipt.tryParse(body)!;
        expect(
          r.cashPaid!.amountMinor +
              (r.walletPaid?.amountMinor ?? 0) +
              r.moveraCredit!.amountMinor,
          r.total!.amountMinor,
        );
      }
    });

    test('the test fixture is the contract copy\'s '
        'fixtures/movera_credit.json', () {
      expect(
        File('test/movera_credit/movera_credit.json').readAsBytesSync(),
        File('contracts/fixtures/movera_credit.json').readAsBytesSync(),
      );
    });

    test('the contract fixture\'s trips agree (the receipt\'s Movera line is '
        'the credit, contract moveraCredit.views)', () {
      for (final trip in (fixture()['trips'] as List).cast<Map>()) {
        final expect_ = trip['expect'] as Map;
        final total = trip['total'] as int;
        final credit = expect_['moveraCredit'] as int;
        final switchOn = trip['switchOn'] == true;
        final receipt = ServerReceipt.tryParse({
          'tripId': 'trp_${trip['name']}',
          'paymentMethod': trip['paymentMethod'],
          'fareLines': [
            for (final line in (trip['fareLines'] as List).cast<Map>())
              // Switch ON: the server sends the line as the credit it paid.
              // Switch OFF: the line is ignored for money and stays as it is.
              if (switchOn && line['paidBy'] == 'movera')
                {...line, 'amount': _money(-credit)}
              else
                line,
          ],
          'total': _money(total),
          // The wallet part is never above what is left of the fare.
          'walletPaid': _money(trip['wallet'] as int),
          'cashPaid': _money(expect_['cashDue'] as int),
        })!;
        expect(
          receipt.moveraCredit?.amountMinor ?? 0,
          credit,
          reason: '${trip['name']}',
        );
      }
    });

    test('owner D4, wallet first: every walletFirst case of the fixture '
        '(wallet part, then Movera, then cash)', () {
      for (final c in (fixture()['walletFirst'] as List).cast<Map>()) {
        final e = c['expect'] as Map;
        final receipt = ServerReceipt.tryParse(
          receiptBody(
            total: c['total'] as int,
            wallet: e['walletPart'] as int,
            cash: e['cashDue'] as int,
            discount: e['moveraCredit'] as int,
          ),
        )!;
        expect(
          receipt.moveraCredit?.amountMinor ?? 0,
          e['moveraCredit'],
          reason: '${c['name']}',
        );
        expect(receipt.cashPaid, Money(e['cashDue'] as int, 'SEK'));
        expect(receipt.walletPaid, Money(e['walletPart'] as int, 'SEK'));
      }
    });

    test('owner D6, weekly cap: the lowered line is the credit; a line '
        'lowered to 0 (cap used up) is today\'s receipt', () {
      for (final c in (fixture()['weeklyCap'] as List).cast<Map>()) {
        final line = (c['expect'] as Map)['discountPaidByMovera'] as int;
        final receipt = ServerReceipt.tryParse(
          receiptBody(cash: 15000 - line, discount: line),
        )!;
        expect(
          receipt.moveraCredit?.amountMinor ?? 0,
          (c['expect'] as Map)['moveraCredit'],
          reason: '${c['name']}',
        );
        expect(receipt.cashPaid, Money(15000 - line, 'SEK'));
      }
    });
  });

  group('receipt rows (contract moveraCredit.labels)', () {
    testWidgets('the tax example: Fare incl. VAT 200, Movera promotion −50, '
        'Paid to driver 150', (tester) async {
      await pumpLines(
        tester,
        receiptBody(total: 20000, cash: 15000, discount: 5000),
      );
      expect(row(tester, fullPriceKey), ['Fare incl. VAT', '200,00 kr']);
      expect(row(tester, discountKey), ['Movera promotion', '−50,00 kr']);
      expect(row(tester, paidInCarKey), ['Paid to driver', '150,00 kr']);
      expect(find.byKey(walletKey), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Promotion paid by Movera on behalf of the rider, part of the fare '
        'for trip trp_credit',
      );
      // The rows in the order of the contract.
      final tops = [
        fullPriceKey,
        discountKey,
        paidInCarKey,
        noteKey,
      ].map((k) => tester.getTopLeft(find.byKey(k)).dy).toList();
      expect(tops, [...tops]..sort());
    });

    testWidgets('owner D4: total 100, wallet 90, Movera 10: paid to driver 0', (
      tester,
    ) async {
      await pumpLines(
        tester,
        receiptBody(total: 10000, wallet: 9000, cash: 0, discount: 1000),
      );
      expect(row(tester, fullPriceKey), ['Fare incl. VAT', '100,00 kr']);
      expect(row(tester, discountKey), ['Movera promotion', '−10,00 kr']);
      expect(row(tester, walletKey), ['Movera Wallet', '−90,00 kr']);
      expect(row(tester, paidInCarKey), ['Paid to driver', '0,00 kr']);
    });

    testWidgets(
      'Fare incl. VAT 150, Movera promotion −15, Paid to driver 135',
      (tester) async {
        await pumpLines(tester, receiptBody());
        expect(row(tester, fullPriceKey), ['Fare incl. VAT', '150,00 kr']);
        expect(row(tester, discountKey), ['Movera promotion', '−15,00 kr']);
        expect(row(tester, paidInCarKey), ['Paid to driver', '135,00 kr']);
        expect(find.byKey(walletKey), findsNothing);
      },
    );

    testWidgets(
      'a wallet part is its own row: Wallet −25, Paid to driver 110',
      (tester) async {
        await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
        expect(row(tester, fullPriceKey), ['Fare incl. VAT', '150,00 kr']);
        expect(row(tester, discountKey), ['Movera promotion', '−15,00 kr']);
        expect(row(tester, walletKey), ['Movera Wallet', '−25,00 kr']);
        expect(row(tester, paidInCarKey), ['Paid to driver', '110,00 kr']);
      },
    );

    testWidgets('sv and fr texts are the contract\'s', (tester) async {
      L10n.use('sv');
      await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
      expect(row(tester, fullPriceKey).first, 'Pris inkl. moms');
      expect(row(tester, discountKey).first, 'Movera-kampanj');
      expect(row(tester, walletKey).first, 'Movera Plånbok');
      expect(row(tester, paidInCarKey).first, 'Betalt till föraren');
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Kampanj betald av Movera för resenärens räkning, del av priset för '
        'resa trp_credit',
      );

      L10n.use('fr');
      await tester.pumpWidget(const SizedBox());
      await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
      expect(row(tester, fullPriceKey).first, 'Prix TTC');
      expect(row(tester, discountKey).first, 'Promotion Movera');
      expect(row(tester, walletKey).first, 'Portefeuille Movera');
      expect(row(tester, paidInCarKey).first, 'Payé au chauffeur');
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Promotion payée par Movera pour le compte du passager, partie du '
        'prix de la course trp_credit',
      );
    });

    testWidgets('a reversed credit (refund) keeps the receipt as paid', (
      tester,
    ) async {
      // The reversal is a ledger entry; what the rider paid does not move.
      final body = receiptBody()..['refunded'] = _money(13500);
      await pumpLines(tester, body);
      expect(row(tester, paidInCarKey), ['Paid to driver', '135,00 kr']);
      expect(find.byKey(const ValueKey('receipt-refunded')), findsOneWidget);
    });
  });
}
