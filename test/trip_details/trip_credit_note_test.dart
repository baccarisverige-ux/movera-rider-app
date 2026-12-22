// Job 4 (owner 2026-12-22, design B; contract 0.18.245): "Download credit
// note" under "Download invoice" on the trip page, one for each refund.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'trip_details_test.dart' as page;

Map<String, dynamic> note(
  String id, {
  int minor = 300,
  String at = '2026-12-21T13:20:00Z',
}) => {
  'creditNoteId': id,
  'number': 'MOV1-K00000$id',
  'refundId': 'rfd_$id',
  'amount': {'amountMinor': minor, 'currency': 'SEK'},
  'refundedAt': at,
  'issuedAt': '2026-12-22T08:00:00Z',
};

Finder button(String id) => find.byKey(ValueKey('trip-credit-note-$id'));
final anyButton = find.byWidgetPredicate(
  (w) => switch (w.key) {
    ValueKey<String>(:final value) =>
      value.startsWith('trip-credit-note-') &&
          !value.startsWith('trip-credit-note-message'),
    _ => false,
  },
);
Finder message(String id) =>
    find.byKey(ValueKey('trip-credit-note-message-$id'));

page.FakeSource withNotes(List<Object?> notes) =>
    page.completedSource()..receipt!['creditNotes'] = notes;

String words(WidgetTester t, String id) => t
    .widgetList<Text>(
      find.descendant(of: button(id), matching: find.byType(Text)),
    )
    .map((text) => text.data)
    .join('|')
    .replaceAll('\u00A0', ' ');

Future<void> tap(WidgetTester t, Finder what) async {
  await t.ensureVisible(what);
  await t.tap(what);
}

void main() {
  setUp(() {
    L10n.use('sv');
    page.saved.clear();
  });
  tearDown(() => L10n.use('en'));

  testWidgets('no credit note from the server: no button', (t) async {
    await page.pumpPage(t, page.testRide(), page.completedSource());
    expect(anyButton, findsNothing);
  });

  for (final (code, title, line) in [
    ('en', 'Download credit note', 'Refund 3,00 kr · 21 Dec 2026'),
    ('sv', 'Ladda ner kreditfaktura', 'Återbetalning 3,00 kr · 21 dec. 2026'),
    ('fr', "Télécharger l'avoir", 'Remboursement 3,00 kr · 21 déc. 2026'),
  ]) {
    testWidgets('under the invoice button, with amount and date, $code', (
      t,
    ) async {
      L10n.use(code);
      final source = withNotes([note('1')]);
      await page.pumpPage(t, page.testRide(), source);
      expect(words(t, '1'), '$title|$line');
      // The date never breaks over two lines (as the amount).
      final date = line.split(' · ').last.replaceAll(' ', '\u00A0');
      expect(find.textContaining(date), findsOneWidget);
      final invoice = t.getRect(
        find.byKey(const ValueKey('trip-invoice-button')),
      );
      final credit = t.getRect(button('1'));
      expect(credit.top, greaterThan(invoice.bottom));
      expect(credit.top - invoice.bottom, lessThan(16));
      expect((credit.left, credit.right), (invoice.left, invoice.right));
      // Nothing is read before the tap.
      expect(source.calls.where((c) => c.startsWith('credit')), isEmpty);
    });
  }

  testWidgets('more refunds: one button each, in the order of the server', (
    t,
  ) async {
    await page.pumpPage(
      t,
      page.testRide(),
      withNotes([
        note('1'),
        note('2', minor: 123450, at: '2026-12-22T10:00:00Z'),
      ]),
    );
    expect(anyButton, findsNWidgets(2));
    expect(words(t, '2'), endsWith('Återbetalning 1 234,50 kr · 22 dec. 2026'));
    expect(
      t.getTopLeft(button('2')).dy,
      greaterThan(t.getBottomLeft(button('1')).dy),
    );
  });

  testWidgets('one tap = one download of that note, saved under its number', (
    t,
  ) async {
    final source = withNotes([note('1'), note('2')])
      ..creditGate = Completer<void>();
    await page.pumpPage(t, page.testRide(), source);
    await tap(t, button('2'));
    await t.pump();
    expect(t.widget<ButtonStyleButton>(button('2')).onPressed, isNull);
    expect(t.widget<ButtonStyleButton>(button('1')).onPressed, isNotNull);
    await t.tap(button('2'), warnIfMissed: false);
    source.creditGate!.complete();
    await t.pumpAndSettle();
    expect(source.calls.where((c) => c.startsWith('credit')), [
      'credit trip_arlanda 2 sv',
    ]);
    expect(source.calls.where((c) => c.startsWith('invoice')), isEmpty);
    expect(page.saved.single.$1, 'MOV1-K000002');
    expect(utf8.decode(page.saved.single.$2), '%PDF-1.7');
    expect(t.widget<ButtonStyleButton>(button('2')).onPressed, isNotNull);
  });

  testWidgets('an empty answer is a failure: nothing is saved', (t) async {
    final source = withNotes([note('1')])..pdf = [];
    await page.pumpPage(t, page.testRide(), source);
    await tap(t, button('1'));
    await t.pumpAndSettle();
    expect(message('1'), findsOneWidget);
    expect(page.saved, isEmpty);
  });

  for (final (name, error) in [
    ('no PDF', null),
    ('offline', ApiError(code: 'network', message: 'offline')),
    ('gone', ApiError(code: 'not_found', message: 'x', statusCode: 404)),
  ]) {
    testWidgets('$name: plain words under that button, a new try works', (
      t,
    ) async {
      final source = withNotes([note('1'), note('2')])..creditError = error;
      if (error == null) source.pdf = null;
      await page.pumpPage(t, page.testRide(), source);
      await tap(t, button('1'));
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(message('1')).data,
        'Kreditfakturan kunde inte hämtas. Försök igen.',
      );
      expect(message('2'), findsNothing);
      expect(page.saved, isEmpty);
      source
        ..creditError = null
        ..pdf = [1];
      await tap(t, button('1'));
      await t.pumpAndSettle();
      expect(message('1'), findsNothing);
      expect(page.saved, hasLength(1));
    });
  }

  testWidgets('a refund before the invoice: the button comes when the invoice '
      'is downloaded', (t) async {
    final source = page.completedSource()
      ..creditNotesAfterInvoice = [note('1')];
    await page.pumpPage(t, page.testRide(), source);
    expect(anyButton, findsNothing);
    await tap(t, find.byKey(const ValueKey('trip-invoice-button')));
    await t.pumpAndSettle();
    expect(page.saved.single.$1, 'MOV1-000007');
    expect(button('1'), findsOneWidget);
  });

  testWidgets('the receipt cannot be read again: the page keeps what it has', (
    t,
  ) async {
    final source = withNotes([note('1')]);
    await page.pumpPage(t, page.testRide(), source);
    source.receipt = null;
    await tap(t, find.byKey(const ValueKey('trip-invoice-button')));
    await t.pumpAndSettle();
    expect(source.calls.where((c) => c.startsWith('receipt')), hasLength(2));
    expect(button('1'), findsOneWidget);
    expect(find.byKey(const ValueKey('trip-invoice-button')), findsOneWidget);
  });

  group('View receipt', () {
    Future<void> openReceipt(WidgetTester t, page.FakeSource source) async {
      await page.pumpPage(t, page.testRide(), source);
      await tap(t, find.text('Visa kvitto'));
      await t.pumpAndSettle();
      expect(find.byType(TripReceiptScreen), findsOneWidget);
    }

    testWidgets('no credit note: no button', (t) async {
      await openReceipt(t, page.completedSource());
      expect(anyButton, findsNothing);
    });

    testWidgets('the same buttons under the invoice button; one downloads', (
      t,
    ) async {
      final source = withNotes([note('1'), note('2')]);
      await openReceipt(t, source);
      expect(anyButton, findsNWidgets(2));
      expect(
        words(t, '1'),
        'Ladda ner kreditfaktura|Återbetalning 3,00 kr · 21 dec. 2026',
      );
      expect(
        t.getTopLeft(button('1')).dy,
        greaterThan(
          t.getBottomLeft(find.byKey(const ValueKey('trip-invoice-button'))).dy,
        ),
      );
      await tap(t, button('2'));
      await t.pumpAndSettle();
      expect(source.calls, contains('credit trip_arlanda 2 sv'));
      expect(page.saved.single.$1, 'MOV1-K000002');
    });

    testWidgets('a failure: its line under that button only', (t) async {
      final source = withNotes([note('1'), note('2')])..pdf = null;
      await openReceipt(t, source);
      await tap(t, button('2'));
      await t.pumpAndSettle();
      expect(message('2'), findsOneWidget);
      expect(message('1'), findsNothing);
    });

    testWidgets('a refund before the invoice: the button comes here, and is '
        'on Trip Details too', (t) async {
      final source = page.completedSource()
        ..creditNotesAfterInvoice = [note('1')];
      await openReceipt(t, source);
      expect(anyButton, findsNothing);
      await tap(t, find.byKey(const ValueKey('trip-invoice-button')));
      await t.pumpAndSettle();
      expect(button('1'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(TripReceiptScreen), findsNothing);
      expect(button('1'), findsOneWidget);
    });
  });

  testWidgets('a note that cannot be read is left out, the others stay', (
    t,
  ) async {
    await page.pumpPage(
      t,
      page.testRide(),
      withNotes([
        null,
        'x',
        note('3')..remove('creditNoteId'),
        note('4')..remove('amount'),
        note('5')..['refundedAt'] = 'soon',
        note('6')..remove('number'),
        note('7'),
      ]),
    );
    expect(anyButton, findsOneWidget);
    expect(button('7'), findsOneWidget);
  });

  for (final code in ['en', 'sv', 'fr']) {
    testWidgets('320 wide with large text, $code: nothing is cut', (t) async {
      L10n.use(code);
      await page.pumpPage(
        t,
        page.testRide(),
        withNotes([note('1', minor: 123450)]),
      );
      t.view.physicalSize = const Size(320, 1400);
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final box = t.getRect(button('1'));
      for (final text in t.renderObjectList<RenderBox>(
        find.descendant(of: button('1'), matching: find.byType(Text)),
      )) {
        final r = text.localToGlobal(Offset.zero) & text.size;
        expect(box.contains(r.topLeft), isTrue);
        expect(box.contains(r.bottomRight), isTrue);
      }
    });
  }

  test("the server's own address is read, in the app's language", () async {
    const live = AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    );
    final asked = <Uri>[];
    final client = MockClient((request) async {
      asked.add(request.url);
      return http.Response.bytes([37, 80], 200);
    });
    final source = ApiTripDetailsSource(
      api: ApiClient(client: client, env: live),
    );
    expect(await source.creditNotePdf('trp_1', 'rcn_1', 'fr'), [37, 80]);
    expect(asked.single.path, endsWith('/trips/trp_1/credit-notes/rcn_1.pdf'));
    expect(asked.single.query, 'lang=fr');
  });
}
