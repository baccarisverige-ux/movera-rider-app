import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

/// L-REFUND-SAME-METHOD, H4 rider part (owner decision 117: "with the same
/// method he pay"): a refund that goes back to Apple Pay or Google Pay names
/// it, not "your card". PROPOSED field `paymentMethod` on GET /rider/refunds
/// (the ride's method; session D names it in the contract). Not merged until
/// the name is final. A card (or no field: an older server) keeps today's
/// words.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  Map<String, Object?> refund(String? method) => {
    'refundId': 'rfd_1',
    'tripId': 'trp_1',
    'amount': {'amountMinor': 300, 'currency': 'SEK'},
    'reason': 'x',
    'status': 'done',
    'destination': 'card',
    'payoutStatus': null,
    'createdAt': DateTime.now()
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String(),
    'cardRefund': {'state': 'sent'},
    'paymentMethod': ?method,
  };

  Future<void> show(WidgetTester tester, Map<String, Object?> item) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = RiderRefundsRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'items': [item],
              'nextCursor': null,
            }),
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
            refunds: repo,
            controller: Harness(balance: const Money(0)).controller,
            onAddVoucher: () async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final lang in ['en', 'sv', 'fr']) {
    for (final (method, name) in [
      ('apple_pay', 'Apple Pay'),
      ('google_pay', 'Google Pay'),
    ]) {
      testWidgets('$lang: a refund to $name names $name', (tester) async {
        L10n.use(lang);
        await show(tester, refund(method));
        final row = find.byKey(const ValueKey('refund-card-rfd_1'));
        expect(row, findsOneWidget);
        expect(
          find.descendant(of: row, matching: find.textContaining(name)),
          findsOneWidget,
        );
        expect(
          find.text(L10n.current.cardRefundRowTitle('3,00\u00A0kr')),
          findsNothing,
        );
      });
    }

    for (final method in ['card', null]) {
      testWidgets('$lang: a card refund ($method) keeps its words', (
        tester,
      ) async {
        L10n.use(lang);
        await show(tester, refund(method));
        expect(
          find.text(L10n.current.cardRefundRowTitle('3,00\u00A0kr')),
          findsOneWidget,
        );
      });
    }
  }
}
