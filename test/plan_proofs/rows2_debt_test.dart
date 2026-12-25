import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Payment rows 2, row 1 (worker 5, 2026-12-22): a card debt as the rider
/// sees it against what the server (b2b9b248) does. Stand-in only.
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _debt({
  String status = 'open',
  int tries = 1,
  String? stopReason,
}) => {
  'tripId': 'trp_debt',
  'amount': {'amountMinor': 18000, 'currency': 'SEK'},
  'status': status,
  'createdAt': '2026-12-16T10:00:00Z',
  'nextRetryAt': null,
  'tries': tries,
  'maxTries': 8,
  'lastResult': 'declined',
  'stopReason': stopReason,
};

class _NoHistory implements WalletHistorySource {
  @override
  Future<WalletHistoryPage> load({String? cursor}) async =>
      const WalletHistoryPage(items: []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  Future<void> wallet(
    WidgetTester tester,
    Map<String, dynamic> debt, {
    Future<String?> Function()? defaultCard,
  }) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ApiClient(
      env: _live,
      client: MockClient(
        (_) async => _json({
          'ownerId': 'rdr_1',
          'balance': {'amountMinor': -18000, 'currency': 'SEK'},
          'updatedAt': '2026-12-16T10:00:00Z',
          'cardDebt': {
            'total': {'amountMinor': 18000, 'currency': 'SEK'},
            'debts': [debt],
          },
        }),
      ),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: WalletHome(
              embedded: true,
              wallet: WalletController(balances: ApiWalletRepository(api: api)),
              history: _NoHistory(),
              debtPayer: CardDebtPayer.forApi(api),
              vouchersAvailable: () async => false,
              defaultCardId: defaultCard,
              walletMethod: () async => null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('card-debt-balance-row-trp_debt')),
      findsOneWidget,
      reason: 'set-up: the debt is on screen',
    );
  }

  group('before Confirm: a ride paid by card takes the debt', () {
    const debt = Money(18000, 'SEK');
    // The brands of the ride list (ride_selection_repository.dart), and what
    // the server takes a debt with: a card, never Apple Pay / Google Pay
    // (contract cardPayments.walletNeverAutomatic).
    for (final brand in ['card:pm_1', 'card']) {
      test('$brand: the rider reads it', () {
        expect(cardDebtForMethod(brand, debt), debt);
      });
    }
    for (final brand in ['cash', 'wallet', 'apple', 'google_pay']) {
      test('control, $brand: no line, the server takes none', () {
        expect(cardDebtForMethod(brand, debt), isNull);
      });
    }
  });

  group('the daily try', () {
    testWidgets('control: the tries still run: "again tomorrow"', (
      tester,
    ) async {
      await wallet(tester, _debt(), defaultCard: () async => 'pm_1');
      expect(find.text(L10n.current.cardDebtTryTomorrow), findsOneWidget);
    });

    // cardDebtRetry.ts dailyCardDebtTries: only status `open`; a debt past
    // its tries is `next_payment` and is never tried by the day again.
    testWidgets('all tries used: the app does not promise tomorrow', (
      tester,
    ) async {
      await wallet(
        tester,
        _debt(status: 'next_payment', tries: 8, stopReason: 'max_tries'),
        defaultCard: () async => 'pm_1',
      );
      expect(find.text(L10n.current.cardDebtTryTomorrow), findsNothing);
    });

    testWidgets('the bank wants the rider: the app does not promise '
        'tomorrow', (tester) async {
      await wallet(
        tester,
        _debt(status: 'next_payment', stopReason: 'authentication_required'),
        defaultCard: () async => 'pm_1',
      );
      expect(find.text(L10n.current.cardDebtTryTomorrow), findsNothing);
    });
  });

  testWidgets('Pay now: a rider with a saved card whose default is Pay in '
      'car can pay with it', (tester) async {
    await tester.runAsync(AppScope.instance.savedCards.load);
    expect(
      AppScope.instance.savedCards.usable(),
      isNotEmpty,
      reason: 'set-up: a saved card',
    );
    // Pay in car is the default: no default card.
    await wallet(tester, _debt(), defaultCard: () async => null);
    expect(find.text(L10n.current.cardDebtPayNowNoCard), findsNothing);
    expect(
      find.byKey(const ValueKey('card-debt-balance-pay-trp_debt')),
      findsOneWidget,
    );
  });
}
