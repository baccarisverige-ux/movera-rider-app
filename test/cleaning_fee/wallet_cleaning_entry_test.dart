import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/cleaning_fee/data/fake_cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/presentation/cleaning_fee_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

/// J23b (leading 18:34, Q87 1): the cleaning claims the server lists are
/// in the Wallet tab, under the refunds and above the receipts; a claim she
/// can act on opens its page; none listed (a zone that is off): nothing.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  Map<String, Object?> claim(String state) => {
    'claimId': 'cl_1',
    'tripId': 'trp_1',
    'state': state,
    'amountAsked': {'amountMinor': 60000, 'currency': 'SEK'},
    'amountApproved': {'amountMinor': 60000, 'currency': 'SEK'},
    'words': '',
    'photos': <Object>[],
    'askedAt': DateTime.now().toUtc().toIso8601String(),
    'decidedAt': DateTime.now().toUtc().toIso8601String(),
    'answerBy': DateTime.now()
        .toUtc()
        .add(const Duration(days: 7))
        .toIso8601String(),
  };

  Future<void> show(
    WidgetTester tester,
    FakeCleaningFeeRepository cleaning,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final refunds = RiderRefundsRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'items': <Object>[], 'nextCursor': null}),
            200,
          ),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletPaymentsTab(
            key: UniqueKey(),
            refunds: refunds,
            cleaningFees: cleaning,
            controller: Harness(balance: const Money(0)).controller,
            onAddVoucher: () async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final row = find.byKey(const ValueKey('cleaning-fee-entry-cl_1'));

  testWidgets('no claim listed: no cleaning row in Wallet', (tester) async {
    await show(tester, FakeCleaningFeeRepository(const []));
    expect(find.text('Cleaning fee'), findsNothing);
  });

  testWidgets('an approved claim: its row in Wallet opens its page', (
    tester,
  ) async {
    final cleaning = FakeCleaningFeeRepository([claim('approved')]);
    await show(tester, cleaning);
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(CleaningFeePage), findsOneWidget);
    expect(find.byType(CleaningFeePage).evaluate().length, 1);
    expect(
      tester.widget<CleaningFeePage>(find.byType(CleaningFeePage)).claimId,
      'cl_1',
    );
  });
}
