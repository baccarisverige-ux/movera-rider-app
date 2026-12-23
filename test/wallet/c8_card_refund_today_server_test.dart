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

/// Job C8 (session A 19:22; the owner saw it on his phone): today's server
/// sends no `cardRefund` yet. A card refund (status done, destination
/// card) then shows NO row and no box at all on the Payments tab of Wallet
/// & Payments; before, the old blue box said "3,00 kr. A card refund goes
/// back to the card; nothing to choose." A refund that waits for the
/// rider's choice keeps its box.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  /// GET /rider/refunds as the server answers today: no `cardRefund`.
  Map<String, Object?> today({
    String id = 'rfd_1',
    String? destination = 'card',
    List<String>? choices,
  }) => {
    'refundId': id,
    'tripId': 'trp_1',
    'amount': {'amountMinor': 300, 'currency': 'SEK'},
    'reason': 'x',
    'status': 'done',
    'destination': destination,
    'payoutStatus': null,
    'createdAt': DateTime.now()
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String(),
    'choices': ?choices,
  };

  Future<void> show(WidgetTester t, List<Map<String, Object?>> items) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WalletPaymentsTab(
            refunds: RiderRefundsRepository(
              api: ApiClient(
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
              ),
            ),
            controller: Harness(balance: const Money(0)).controller,
            onAddVoucher: () async => false,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder keyStarting(String start) => find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith(start),
  );

  testWidgets('a card refund without cardRefund: no row and no box', (t) async {
    await show(t, [today()]);
    expect(find.text(L10n.current.refundToCard), findsNothing);
    expect(find.textContaining('nothing to choose'), findsNothing);
    expect(keyStarting('refund-card-'), findsNothing);
    expect(keyStarting('refund-waiting-'), findsNothing);
    expect(find.textContaining('3,00'), findsNothing);
    expect(find.textContaining('refunded to your card'), findsNothing);
  });

  testWidgets('a refund that waits for the choice keeps its box', (t) async {
    await show(t, [
      today(),
      today(
        id: 'rfd_waits',
        destination: null,
        choices: ['wallet', 'swish', 'bank'],
      ),
    ]);
    expect(find.byKey(const ValueKey('refund-waiting-rfd_waits')), findsOne);
    expect(find.text(L10n.current.refundWaitingTitle), findsOne);
    expect(keyStarting('refund-card-'), findsNothing);
    expect(find.text(L10n.current.refundToCard), findsNothing);
  });
}
