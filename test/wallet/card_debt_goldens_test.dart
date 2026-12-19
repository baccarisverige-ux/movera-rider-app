import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Wave 2 (Fable F2 fix 4): goldens of the Pay now row vs pictures d-1
/// (unpaid + Pay now), d-5 (paid) and d-6 (declined sheet), EN + SV, at
/// 320 / 375 / 430 px, text scale 1.3. Update only from this branch:
///   flutter test --update-goldens test/wallet/card_debt_goldens_test.dart
class _Confirmer implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String id) async =>
      const CardActionSucceeded();
}

CardDebtPayer _payer() => CardDebtPayer(
  api: ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient(
      (_) async => http.Response(
        jsonEncode({
          'code': 'conflict',
          'message': 'payment_declined',
          'requestId': 'r1',
          'retryable': false,
          'reason': 'payment_declined',
        }),
        402,
        headers: {'content-type': 'application/json'},
      ),
    ),
  ),
  confirmer: _Confirmer(),
);

CardDebt _debt(CardDebtStatus status) => CardDebt(
  tripId: 'trp_1',
  amount: const Money(17900, 'SEK'),
  status: status,
  createdAt: DateTime.utc(2026, 12, 10, 8),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // Fable re-check: load every font the row and the d-6 sheet use BEFORE
    // the first pump, so the first image renders like the others.
    for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600]) {
      for (final style in [
        GoogleFonts.roboto(fontWeight: w),
        GoogleFonts.poppins(fontWeight: w),
      ]) {
        try {
          await GoogleFonts.pendingFonts([style]);
        } catch (_) {
          // Not bundled here: that font draws as test blocks in every image.
        }
      }
    }
  });

  Future<void> pump(
    WidgetTester tester,
    String lang,
    double width,
    CardDebtStatus status,
  ) async {
    L10n.use(lang);
    addTearDown(() => L10n.use('en'));
    tester.view.physicalSize = Size(width, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            backgroundColor: Colors.white,
            body: Padding(
              padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CardDebtBalanceRow(
                    debt: _debt(status),
                    payer: _payer(),
                    walletMethod: null,
                    savedCardId: 'pm_card_1',
                    savedCardName: 'VISA •••• 4242',
                    onPaid: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final lang in ['en', 'sv']) {
    for (final width in [320.0, 375.0, 430.0]) {
      final w = width.toInt();
      testWidgets('d-1 $lang $w', (tester) async {
        await pump(tester, lang, width, CardDebtStatus.open);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/d1_unpaid_${lang}_$w.png'),
        );
      });
      testWidgets('d-5 $lang $w', (tester) async {
        await pump(tester, lang, width, CardDebtStatus.paid);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/d5_paid_${lang}_$w.png'),
        );
      });
      testWidgets('d-6 $lang $w', (tester) async {
        await pump(tester, lang, width, CardDebtStatus.open);
        await tester.tap(
          find.byKey(const ValueKey('card-debt-balance-pay-trp_1')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/d6_declined_${lang}_$w.png'),
        );
      });
    }
  }
}
