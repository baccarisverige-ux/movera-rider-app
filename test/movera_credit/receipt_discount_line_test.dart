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
/// `contract.json#moveraCredit`, approved mockup
/// plan/mockups/lane-b-rider-receipt.png): a pay-in-car receipt with a
/// discount paid by Movera shows Full price, Discount from Movera −X,
/// Wallet −Y (if any) and Paid in car Z. The amounts are the server's
/// (`total`, `walletPaid`, `cashPaid`, the `discount` fare line
/// `paidBy: movera`); the app never works out a price.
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

const fullPriceKey = ValueKey('receipt-full-price');
const discountKey = ValueKey('receipt-movera-discount');
const walletKey = ValueKey('receipt-wallet-paid');
const paidInCarKey = ValueKey('receipt-paid-in-car');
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

  group('parse', () {
    test('the Movera credit is the discount the rider did not pay in the car '
        '(fixture discount_15_of_150: collect 135, credit 15)', () {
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

    test('a credit capped at the cash (fixture credit_capped_at_cash) is the '
        'amount Movera paid, not the whole discount', () {
      final receipt = ServerReceipt.tryParse(
        receiptBody(wallet: 14000, cash: 0),
      )!;
      expect(receipt.moveraCredit, const Money(1000, 'SEK'));
    });

    test('cashPaid + walletPaid + moveraCredit = total to the minor unit', () {
      for (final body in [
        receiptBody(),
        receiptBody(wallet: 2500, cash: 11000),
        receiptBody(wallet: 14000, cash: 0),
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

    test('the contract fixture fixtures/movera_credit.json agrees', () {
      final fixture =
          jsonDecode(
                File(
                  'test/movera_credit/movera_credit.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      for (final trip in (fixture['trips'] as List).cast<Map>()) {
        final expect_ = trip['expect'] as Map;
        final total = trip['total'] as int;
        final wallet = trip['wallet'] as int;
        final method = trip['paymentMethod'] as String;
        final receipt = ServerReceipt.tryParse({
          'tripId': 'trp_${trip['name']}',
          'paymentMethod': method,
          'fareLines': trip['fareLines'],
          'total': _money(total),
          'walletPaid': _money(wallet),
          'cashPaid': _money(expect_['cashDue'] as int),
        })!;
        expect(
          receipt.moveraCredit?.amountMinor ?? 0,
          expect_['moveraCredit'],
          reason: '${trip['name']}',
        );
      }
    });
  });

  group('receipt lines (mockup lane-b-rider-receipt)', () {
    testWidgets('Full price, Discount from Movera −15, Paid in car 135', (
      tester,
    ) async {
      await pumpLines(tester, receiptBody());
      expect(row(tester, fullPriceKey), ['Full price', '150,00 kr']);
      expect(row(tester, discountKey), ['Discount from Movera', '−15,00 kr']);
      expect(row(tester, paidInCarKey), ['Paid in car', '135,00 kr']);
      expect(find.byKey(walletKey), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Movera paid the 15,00 kr discount to the driver.',
      );
    });

    testWidgets('a wallet part is its own line: Wallet −25, Paid in car 110', (
      tester,
    ) async {
      await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
      expect(row(tester, fullPriceKey), ['Full price', '150,00 kr']);
      expect(row(tester, discountKey), ['Discount from Movera', '−15,00 kr']);
      expect(row(tester, walletKey), ['Movera Wallet', '−25,00 kr']);
      expect(row(tester, paidInCarKey), ['Paid in car', '110,00 kr']);
    });

    testWidgets('sv and fr texts', (tester) async {
      L10n.use('sv');
      await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
      expect(row(tester, fullPriceKey).first, 'Fullt pris');
      expect(row(tester, discountKey).first, 'Rabatt från Movera');
      expect(row(tester, walletKey).first, 'Movera Plånbok');
      expect(row(tester, paidInCarKey).first, 'Betalt i bilen');
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Movera betalade rabatten på 15,00 kr till föraren.',
      );

      L10n.use('fr');
      await tester.pumpWidget(const SizedBox());
      await pumpLines(tester, receiptBody(wallet: 2500, cash: 11000));
      expect(row(tester, fullPriceKey).first, 'Prix normal');
      expect(row(tester, discountKey).first, 'Remise de Movera');
      expect(row(tester, walletKey).first, 'Portefeuille Movera');
      expect(row(tester, paidInCarKey).first, 'Payé dans la voiture');
      expect(
        tester.widget<Text>(find.byKey(noteKey)).data,
        'Movera a payé la remise de 15,00 kr au chauffeur.',
      );
    });

    testWidgets('a reversed credit (refund) keeps the receipt as paid', (
      tester,
    ) async {
      // The reversal is a ledger entry; what the rider paid does not move.
      final body = receiptBody()..['refunded'] = _money(13500);
      await pumpLines(tester, body);
      expect(row(tester, paidInCarKey), ['Paid in car', '135,00 kr']);
      expect(find.byKey(const ValueKey('receipt-refunded')), findsOneWidget);
    });
  });
}
