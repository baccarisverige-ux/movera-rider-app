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

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// Job C7 (2026-12-22): a fixed height never cuts a text. At 320 wide, in
/// English, Swedish and French, at text 1.0, 1.6, 2.0 and 3.12.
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
    client: MockClient((r) async => http.Response('{}', 500)),
  ),
  confirmer: _Confirmer(),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required String language,
  required double text,
  double width = 320,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 900);
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  // (a) The debt row's "Pay now" (a 32 pt pill) inside the balance card:
  // 20 pt page margin and 16 pt card padding on each side.
  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('(a) debt row "Pay now" whole at 320, text $text', (
      tester,
    ) async {
      final faults = <String>[];
      for (final language in const ['en', 'sv', 'fr']) {
        final errors = await collectFlutterErrors(() async {
          await _pump(
            tester,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: CardDebtBalanceRow(
                debt: CardDebt(
                  tripId: 'trp_1',
                  amount: const Money(17900, 'SEK'),
                  status: CardDebtStatus.open,
                  createdAt: DateTime.utc(2026, 12, 10, 8),
                ),
                payer: _payer(),
                walletMethod: null,
                savedCardId: 'pm_card_1',
                savedCardName: 'VISA •••• 4242',
                onPaid: () {},
              ),
            ),
            language: language,
            text: text,
          );
          final pay = find.byKey(
            const ValueKey('card-debt-balance-pay-trp_1'),
          );
          final fault = controlFault(tester, pay);
          if (fault != null) faults.add('$language: Pay now $fault');
          for (final f in faultsIn(tester, pay)) {
            faults.add('$language: Pay now $f');
          }
        });
        for (final e in errors) {
          faults.add('$language: ${e.split('\n').first}');
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
