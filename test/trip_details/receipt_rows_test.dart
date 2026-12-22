// L-RECEIPT-REFUND, L-RECEIPT-CREDIT, L-RECEIPT-OLD-DEBT: Trip Details and
// View receipt name the money given back, the wallet part and an old unpaid
// fee paid with this ride, from the server's receipt (contract
// finish.receipt.fields: refunded, walletPaid, debtIncluded).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';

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

  // L-RECEIPT-PAID-BY-CARD (Fable 1, 2026-12-22; contract 0.18.247): cardPaid
  // is what was really taken from the card, cardOpen what is still to be paid.
  group('what the card really paid', () {
    Future<List<String>> summary(WidgetTester t, Json json) async {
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
      return money(t);
    }

    const total = 'Total|589,00 kr';
    const wallet = 'Movera Wallet|60,00 kr';
    final promotion = [
      {'code': 'distance', 'amount': sek(58900)},
      {'code': 'discount', 'amount': sek(-1970), 'paidBy': 'movera'},
    ];
    for (final (name, more, rows, visa) in [
      ('all by card: as today', {'cardPaid': 58900}, <String>[], true),
      (
        'credit and card',
        {'walletPaid': 6000, 'cardPart': 52900, 'cardPaid': 52900},
        [wallet, 'Card|529,00 kr'],
        true,
      ),
      (
        'refused, nothing paid yet',
        {'cardPart': 58900, 'cardPaid': 0, 'cardOpen': 58900},
        ['Not paid yet|589,00 kr'],
        false,
      ),
      (
        'credit, the card refused',
        {
          'walletPaid': 6000,
          'cardPart': 52900,
          'cardPaid': 0,
          'cardOpen': 52900,
        },
        [wallet, 'Not paid yet|529,00 kr'],
        false,
      ),
      (
        'a part paid, a part open',
        {'cardPart': 58900, 'cardPaid': 40000, 'cardOpen': 18900},
        ['Card|400,00 kr', 'Not paid yet|189,00 kr'],
        true,
      ),
      (
        'a part written off: the difference is not named',
        {'cardPart': 58900, 'cardPaid': 40000},
        ['Card|400,00 kr'],
        true,
      ),
      (
        'credit paid all',
        {'walletPaid': 58900, 'cardPart': 0, 'cardPaid': 0},
        ['Movera Wallet|589,00 kr'],
        false,
      ),
      ('never charged', {'cardPaid': 0}, <String>[], false),
    ]) {
      testWidgets(name, (t) async {
        final json = receipt({
          for (final MapEntry(:key, :value) in more.entries) key: sek(value),
        });
        final label = find.textContaining('Visa', findRichText: true);
        expect(await details(t, json), [total, ...rows]);
        expect(label, visa ? findsOneWidget : findsNothing);
        expect((await opened(t, json)).skip(1), [total, ...rows]);
        expect(label, visa ? findsOneWidget : findsNothing);
        expect(find.text(''), findsNothing);
        expect(await summary(t, json), [total, ...rows]);
      });
    }

    testWidgets('with a promotion', (t) async {
      final json = receipt({
        'fareLines': promotion,
        'cardPart': sek(56930),
        'cardPaid': sek(0),
        'cardOpen': sek(56930),
      });
      expect(await details(t, json), [
        'Ride|589,00 kr',
        'Movera promotion|−19,70 kr',
        'Total|569,30 kr',
        'Not paid yet|569,30 kr',
      ]);
      final open = await summary(t, json);
      expect(open.last, 'Not paid yet|569,30 kr');
      expect(open.where((row) => row.startsWith('Card|')), isEmpty);
      json
        ..remove('cardOpen')
        ..['cardPaid'] = sek(56930);
      expect((await details(t, json)).last, 'Total|569,30 kr');
      expect((await summary(t, json)).last, 'Card|569,30 kr');
    });

    testWidgets('a cancellation fee the card did not pay', (t) async {
      Future<List<String>> fee(Json more) async {
        await page.pumpPage(
          t,
          page.testRide(
            status: ReservationStatus.cancelled,
            fee: const Money(5000, 'SEK'),
          ),
          page.FakeSource(
            tripJson: {
              'tripId': 'trip_arlanda',
              'status': 'cancelled_by_rider',
              'ratingStatus': 'not_requested',
              'pickedUp': false,
            },
            receipt: receipt({'total': sek(5000), 'pickedUp': false, ...more}),
          ),
        );
        return money(t);
      }

      const row = 'Cancellation fee|50,00 kr';
      final visa = find.textContaining('Visa', findRichText: true);
      expect(await fee({'cardPaid': sek(5000)}), [row]);
      expect(visa, findsOneWidget);
      expect(await fee({'cardPaid': sek(0), 'cardOpen': sek(5000)}), [
        row,
        'Not paid yet|50,00 kr',
      ]);
      expect(visa, findsNothing);
    });

    testWidgets('a wrong amount, Klarna and cash: as without the fields', (
      t,
    ) async {
      for (final Json more in [
        {
          'cardPaid': {'amountMinor': 0, 'currency': 'EUR'},
          'cardOpen': {'amountMinor': 58900, 'currency': 'EUR'},
        },
        {'cardPaid': sek(-1), 'cardOpen': sek(58900)},
        {'cardOpen': sek(58900)},
        {'cardPaid': sek(58900), 'cardOpen': sek(0)},
        {'cardPaid': 0, 'cardOpen': 58900},
        {
          'cardPaid': sek(0),
          'cardOpen': sek(58900),
          'appPaymentMethod': 'klarna',
        },
        {'cardPaid': sek(0), 'cardOpen': sek(58900), 'paymentMethod': 'cash'},
      ]) {
        expect(await details(t, receipt(more)), [total], reason: '$more');
        expect(
          find.textContaining('Visa', findRichText: true),
          findsOneWidget,
          reason: '$more',
        );
      }
    });

    for (final (language, words) in [
      ('sv', 'Inte betalt än'),
      ('fr', 'Pas encore payé'),
    ]) {
      testWidgets('$language: $words', (t) async {
        L10n.use(language);
        final json = receipt({'cardPaid': sek(0), 'cardOpen': sek(58900)});
        expect((await details(t, json)).last, '$words|589,00 kr');
        expect((await opened(t, json)).last, '$words|589,00 kr');
        expect((await summary(t, json)).last, '$words|589,00 kr');
      });
    }

    testWidgets('Not paid yet opens Wallet and is read again after it', (
      t,
    ) async {
      final json = receipt({'cardPaid': sek(0), 'cardOpen': sek(58900)});
      final row = find.text('Not paid yet');
      for (final open in [details, opened, summary]) {
        json
          ..['cardPaid'] = sek(0)
          ..['cardOpen'] = sek(58900);
        await open(t, json);
        await t.ensureVisible(row);
        final area = find.ancestor(of: row, matching: find.byType(InkWell));
        expect(t.getSize(area.first).height, greaterThanOrEqualTo(44));
        await t.tap(row);
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
        expect(find.byType(DeferredScreen), findsOneWidget);
        json
          ..remove('cardOpen')
          ..['cardPaid'] = sek(58900);
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(DeferredScreen), findsNothing);
        expect(row, findsNothing);
      }
    });
  });
}
