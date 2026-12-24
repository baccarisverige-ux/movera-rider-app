// Job 21 (contract longRide.price.line): the part above the agreed price is
// one server fare line, `delay`. It is said wherever the ride's total is.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../contracts/contract_fixtures.dart';
import 'trip_details_test.dart' as page;

Map<String, dynamic> line(String code, Object? minor, {String cur = 'SEK'}) => {
  'code': code,
  'amount': {'amountMinor': minor, 'currency': cur},
};

/// Total 589,00: the agreed 489,00 and 100,00 more.
Map<String, dynamic> receipt([List<Object?>? lines]) => {
  ...page.receiptJson('trip_arlanda'),
  'fareLines': lines ?? [line('base', 48900), line('delay', 10000)],
};

final row = find.byKey(const ValueKey('receipt-longer-ride'));

String text(WidgetTester t, Finder f) => t
    .widgetList<Text>(find.descendant(of: f, matching: find.byType(Text)))
    .map((x) => x.data)
    .join('|')
    .replaceAll('\u00A0', ' ');

Finder amount(String words) => find.byWidgetPredicate(
  (w) => w is Text && w.data?.replaceAll('\u00A0', ' ') == words,
);

Future<void> details(WidgetTester t, Map<String, dynamic> json) =>
    page.pumpPage(t, page.testRide(), page.completedSource()..receipt = json);

Future<void> openReceipt(WidgetTester t, Map<String, dynamic> json) async {
  await details(t, json);
  final open = find.byKey(const ValueKey('trip-row-receipt'));
  await t.ensureVisible(open);
  await t.tap(open);
  await t.pumpAndSettle();
  expect(find.byType(TripReceiptScreen), findsOneWidget);
}

/// The ride summary and the sheet in Activity.
Future<void> lines(
  WidgetTester t,
  Map<String, dynamic> json, {
  bool total = true,
}) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ServerReceiptLines(
          rideId: 'trip_arlanda',
          showTotal: total,
          loader: (_) async => ServerReceipt.tryParse(json),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() => L10n.use('sv'));
  tearDown(() => L10n.use('en'));

  for (final code in ['en', 'sv', 'fr']) {
    testWidgets("Trip Details says it in the contract's word, $code", (
      t,
    ) async {
      L10n.use(code);
      final word =
          (((contract['longRide'] as Map)['texts'] as Map)['line']
              as Map)[code];
      await details(t, receipt());
      expect(text(t, row), '$word|100,00 kr');
      expect(
        text(t, find.byKey(const ValueKey('trip-total'))),
        endsWith('589,00 kr'),
      );
      // Above the total: never read as something on top of it.
      expect(
        t.getBottomLeft(row).dy,
        lessThanOrEqualTo(
          t.getTopLeft(find.byKey(const ValueKey('trip-total'))).dy,
        ),
      );
    });
  }

  testWidgets('View receipt: ride + longer ride = total', (t) async {
    await openReceipt(t, receipt());
    expect(amount('489,00 kr'), findsOneWidget);
    expect(text(t, row), 'Längre resa|100,00 kr');
    // The big total and the card's last line.
    expect(amount('589,00 kr'), findsNWidgets(2));
  });

  testWidgets('View receipt: more than what is left to pay = as today, never '
      'a negative ride', (t) async {
    // Movera's promotion pays 500,00 of 589,00: the total shown is 89,00.
    final json = receipt([
      line('base', 48900),
      line('delay', 10000),
      {...line('discount', -50000), 'paidBy': 'movera'},
    ]);
    json['paymentMethod'] = 'cash';
    json['cashPaid'] = {'amountMinor': 8900, 'currency': 'SEK'};
    await openReceipt(t, json);
    expect(row, findsNothing);
    expect(amount('589,00 kr'), findsOneWidget);
    expect(amount('89,00 kr'), findsNWidgets(2));
  });

  testWidgets('the ride summary and the sheet in Activity say it', (t) async {
    await lines(t, receipt(), total: false);
    expect(text(t, row), 'Längre resa|100,00 kr');
    await lines(t, receipt());
    expect(text(t, row), 'Längre resa|100,00 kr');
    // The sheet has the total here: the line stands above it.
    expect(
      t.getBottomLeft(row).dy,
      lessThanOrEqualTo(
        t.getTopLeft(find.byKey(const ValueKey('receipt-total'))).dy,
      ),
    );
  });

  for (final (name, fare) in [
    ('no fare lines (an old server)', null),
    ('no delay line', [line('base', 58900)]),
    ('a delay of 0', [line('base', 58900), line('delay', 0)]),
    ('another currency', [line('delay', 10000, cur: 'EUR')]),
    ('more than the total', [line('base', 100), line('delay', 58901)]),
    ('not readable', ['x', line('delay', 'much')]),
  ]) {
    testWidgets('$name: every screen as today', (t) async {
      final json = receipt(fare ?? []);
      if (fare == null) json.remove('fareLines');
      await openReceipt(t, json);
      expect(row, findsNothing);
      // Ride, total and the big total.
      expect(amount('589,00 kr'), findsNWidgets(3));
      await t.tap(find.byTooltip(L10n.current.back));
      await t.pumpAndSettle();
      expect(row, findsNothing);
      await lines(t, json);
      expect(row, findsNothing);
      expect(find.byKey(const ValueKey('receipt-total')), findsOneWidget);
    });
  }
}
