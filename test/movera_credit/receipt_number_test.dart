import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/l10n/generated/app_localizations_en.dart';
import 'package:movera_rider/l10n/generated/app_localizations_fr.dart';
import 'package:movera_rider/l10n/generated/app_localizations_sv.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'receipt_discount_line_test.dart' show pumpLines, receiptBody;

/// Contract v0.18.209 `moveraCredit.receiptNumber` (owner 2026-12-11): a new
/// running receipt number per country and year (`SE-2027-000123`), given at
/// the paid end of every trip and printed on the rider's receipt. Shown as
/// the server sent it; absent (an older trip or server) = today's receipt.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));
  const numberKey = ValueKey('receipt-number');
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  final rn =
      (contract['moveraCredit'] as Map<String, dynamic>)['receiptNumber']
          as Map<String, dynamic>;

  testWidgets('the receipt shows the receipt number', (tester) async {
    await pumpLines(tester, {
      ...receiptBody(),
      'receiptNumber': 'SE-2027-000123',
    });
    expect(find.byKey(numberKey), findsOneWidget);
    expect(find.text('Receipt number'), findsOneWidget);
    expect(find.text('SE-2027-000123'), findsOneWidget);
  });

  testWidgets('a card trip shows it too (every paid end)', (tester) async {
    await pumpLines(tester, {
      ...receiptBody(method: 'card', cash: 0, discount: 0),
      'receiptNumber': 'FR-2027-000001',
    });
    expect(find.text('FR-2027-000001'), findsOneWidget);
  });

  testWidgets('no number (older trip or server) = no row', (tester) async {
    await pumpLines(tester, receiptBody());
    expect(find.byKey(numberKey), findsNothing);
  });

  test('only the contract form is taken', () {
    final pattern = RegExp(rn['pattern'] as String);
    for (final v in ['SE-2027-000123', 'TN-2027-1000000']) {
      expect(ServerReceipt.receiptNumberOf(v), v);
      expect(pattern.hasMatch(v), isTrue);
    }
    for (final v in <Object?>['SE-2027-123', 'se-2027-000123', '', 7, null]) {
      expect(ServerReceipt.receiptNumberOf(v), isNull, reason: '$v');
    }
  });

  test('the label is the contract text in sv, en and fr', () {
    final label = (rn['texts'] as Map<String, dynamic>)['label'] as Map;
    expect(AppLocalizationsEn().receiptNumberLabel, label['en']);
    expect(AppLocalizationsSv().receiptNumberLabel, label['sv']);
    expect(AppLocalizationsFr().receiptNumberLabel, label['fr']);
  });
}
