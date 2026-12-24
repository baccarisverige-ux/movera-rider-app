import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_history_section.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Q81 (contract 0.18.263 debtModel.debtLeft; leading 2026-12-23: L's
/// words "Unpaid fees remain", drafts for the owner). A debt_paid or
/// card_debt_paid row says unpaid fees remain only when ITS OWN debtLeft
/// is above 0; 0 or absent says nothing more; other kinds never.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  Map<String, Object?> sek(int minor) => {
    'amountMinor': minor,
    'currency': 'SEK',
  };

  Map<String, Object?> entry(
    String id,
    String kind, {
    int amount = 6500,
    Object? debtLeft,
    bool hasDebtLeft = true,
  }) => {
    'entryId': id,
    'ownerId': 'rdr_1',
    'amount': sek(amount),
    'kind': kind,
    'tripId': 'trp_1',
    'at': '2026-12-20T10:00:00Z',
    if (hasDebtLeft) 'debtLeft': debtLeft,
  };

  Future<void> show(WidgetTester tester, List<Object> items) async {
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'items': items, 'nextCursor': null}),
          200,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WalletHistorySection(source: ApiWalletHistory(api: api)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inRow(String id, String text) => find.descendant(
    of: find.byKey(ValueKey('wallet-history-$id')),
    matching: find.text(text),
  );

  for (final lang in ['en', 'sv', 'fr']) {
    testWidgets('$lang: debtLeft above 0 says unpaid fees remain, on that '
        'row only', (tester) async {
      L10n.use(lang);
      final words = L10n.current.walletDebtLeftRemains;
      await show(tester, [
        entry('a', 'debt_paid', debtLeft: sek(6500)),
        entry('b', 'card_debt_paid', amount: -3000, debtLeft: sek(2000)),
        entry('c', 'debt_paid', debtLeft: sek(0)),
        entry('d', 'debt_paid', hasDebtLeft: false),
        entry('e', 'charge', amount: -9000, debtLeft: sek(500)),
        entry(
          'f',
          'debt_paid',
          debtLeft: {'amountMinor': 100, 'currency': 'TND'},
        ),
      ]);
      expect(inRow('a', words), findsOneWidget);
      expect(inRow('b', words), findsOneWidget);
      for (final id in ['c', 'd', 'e', 'f']) {
        expect(inRow(id, words), findsNothing, reason: id);
      }
    });
  }

  test('the words are the leading session\'s drafts', () {
    L10n.use('en');
    expect(L10n.current.walletDebtLeftRemains, 'Unpaid fees remain');
  });
}
