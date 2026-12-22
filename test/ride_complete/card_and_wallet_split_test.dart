// L-CREDIT-CARD-SPLIT: a card ride with Movera credit and no promotion names
// both parts, the wallet and the card, on every receipt screen. Only when
// the server says the card's part (contract `cardPart`) and the parts add up
// to the total; else only the wallet part, which the receipt always has.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../promotions/s1_card_answers.dart';
import '../trip_details/trip_details_test.dart' as page;

typedef Json = Map<String, dynamic>;

Json sek(int minor) => {'amountMinor': minor, 'currency': 'SEK'};

/// The server's receipt of 217,00 with 30,00 from the wallet and a cash tip
/// of 10,00, without the promotion line: the card pays 187,00.
Json receipt({Object? part = 18700, int wallet = 3000, String? app}) {
  final json = cardWalletTipAnswer['receipt'] as Json;
  return {
    ...json,
    'tripId': 'trip_arlanda',
    'fareLines': [
      for (final line in json['fareLines'] as List)
        if ((line as Map)['code'] != 'discount') line,
    ],
    'walletPaid': sek(wallet),
    if (part is int) 'cardPart': sek(part),
    'appPaymentMethod': ?app,
  };
}

String row(WidgetTester t, String key) => t
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Text),
      ),
    )
    .map((x) => (x.data ?? '').replaceAll('\u00A0', ' '))
    .join('|');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));

  Future<void> details(WidgetTester t, Json json) =>
      page.pumpPage(t, page.testRide(), page.completedSource()..receipt = json);

  Future<void> openReceipt(WidgetTester t, Json json) async {
    await details(t, json);
    final open = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(open);
    await t.tap(open);
    await t.pumpAndSettle();
  }

  Future<void> summary(WidgetTester t, Json json) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServerReceiptLines(
            rideId: 'trip_arlanda',
            showTotal: true,
            loader: (_) async => ServerReceipt.tryParse(json),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final (language, wallet, card) in [
    ('en', 'Movera Wallet', 'Card'),
    ('sv', 'Movera Plånbok', 'Kort'),
    ('fr', 'Portefeuille Movera', 'Carte'),
  ]) {
    testWidgets('$language: 217,00 = wallet 30,00 + card 187,00', (t) async {
      L10n.use(language);
      for (final open in [details, openReceipt]) {
        await open(t, receipt());
        expect(row(t, 'trip-wallet-paid'), '$wallet|30,00 kr');
        expect(row(t, 'trip-card-paid'), '$card|187,00 kr');
      }
      await summary(t, receipt());
      expect(row(t, 'receipt-total'), endsWith('|217,00 kr'));
      expect(row(t, 'receipt-wallet-paid'), '$wallet|30,00 kr');
      expect(row(t, 'receipt-paid-by-card'), '$card|187,00 kr');
      expect(row(t, 'receipt-tip'), endsWith('|10,00 kr'));
      expect(
        find.byKey(const ValueKey('receipt-movera-promotion')),
        findsNothing,
      );
    });
  }

  for (final (name, json) in [
    ('no cardPart (an older server)', receipt(part: null)),
    ('the parts do not add up', receipt(part: 21700)),
    ('nothing from the wallet', receipt(part: 21700, wallet: 0)),
    ('Klarna', receipt(app: 'klarna')),
    ('in the car', {...receipt(), 'paymentMethod': 'cash'}),
  ]) {
    testWidgets('$name: no card part, the wallet part alone', (t) async {
      for (final open in [details, openReceipt, summary]) {
        await open(t, json);
        for (final key in [
          'trip-card-paid',
          'trip-car-paid',
          'receipt-paid-by-card',
          'receipt-paid-to-driver',
        ]) {
          expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
        }
        final wallet = (json['walletPaid'] as Json)['amountMinor'] as int;
        expect(
          find.byKey(
            ValueKey(
              open == summary ? 'receipt-wallet-paid' : 'trip-wallet-paid',
            ),
          ),
          wallet > 0 ? findsOneWidget : findsNothing,
        );
        expect(find.textContaining('217,00'), findsWidgets);
      }
    });
  }
}
