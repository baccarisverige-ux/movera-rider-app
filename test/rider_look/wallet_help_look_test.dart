import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_balance_row.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_rows.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'look_page.dart';

/// The approved look of an unpaid ride in the wallet (and after it is paid),
/// Select ride and How can we help you.
class _NoConfirmer implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String id) async =>
      const CardActionSucceeded();
}

final _payer = CardDebtPayer(
  api: ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((_) async => http.Response('{}', 500)),
  ),
  confirmer: _NoConfirmer(),
);

const _cards = [
  SavedCard(
    id: 'pm_1',
    brand: 'visa',
    last4: '4242',
    expMonth: 4,
    expYear: 2030,
    holder: 'A',
  ),
  SavedCard(
    id: 'pm_2',
    brand: 'mastercard',
    last4: '4444',
    expMonth: 4,
    expYear: 2030,
    holder: 'A',
  ),
];

/// The row on the grey "Movera balance" card of the wallet page.
Widget _row(CardDebtStatus status, {String? card = 'pm_1'}) => Scaffold(
  backgroundColor: Colors.white,
  body: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 100, 20, 0),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2F7),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(63, 16, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: CardDebtBalanceRow(
                debt: CardDebt(
                  tripId: 'trp_1',
                  amount: const Money(17900, 'SEK'),
                  status: status,
                  createdAt: DateTime.utc(2026, 12, 10, 8),
                ),
                payer: _payer,
                walletMethod: null,
                savedCardId: card,
                onPaid: () {},
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);

SupportRide _ride(String title, {bool cancelled = false}) => SupportRide(
  title: title,
  when: DateTime(2026, 12, 20, 14, 5),
  price: 249,
  image: '',
  cancelled: cancelled,
);

final _pages = <String, Future<void> Function(WidgetTester, LookCase)>{
  'unpaid': (tester, c) =>
      pumpLook(tester, c, _row(CardDebtStatus.nextPayment)),
  'unpaid_no_card': (tester, c) =>
      pumpLook(tester, c, _row(CardDebtStatus.nextPayment, card: null)),
  'disputed': (tester, c) => pumpLook(tester, c, _row(CardDebtStatus.disputed)),
  'paid': (tester, c) => pumpLook(tester, c, _row(CardDebtStatus.paid)),
  'which_card': (tester, c) async {
    late BuildContext page;
    await pumpLook(
      tester,
      c,
      Scaffold(
        backgroundColor: const Color(0xFF8A8A8A),
        body: Builder(
          builder: (context) {
            page = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    // ignore: unawaited_futures
    chooseCardForDebt(page, _cards);
    await tester.pumpAndSettle();
  },
  'select_ride_empty': (tester, c) =>
      pumpLook(tester, c, SelectSupportRide(loadRides: () async => const [])),
  'select_ride': (tester, c) => pumpLook(
    tester,
    c,
    SelectSupportRide(
      loadRides: () async => [
        _ride('To Odenplan'),
        _ride('To Slussen', cancelled: true),
      ],
    ),
  ),
  'help': (tester, c) => pumpLook(tester, c, const HowCanWeHelp()),
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: page, value: open) in _pages.entries) {
    for (final c in lookCases) {
      testWidgets('picture: $page, ${c.name}', (tester) async {
        await open(tester, c);
        //RECTS
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(lookShot),
          matchesGoldenFile('goldens/more_${page}_${c.name}.png'),
        );
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('Select ride and Help are blue up to the iPhone edge', (
    tester,
  ) async {
    for (final page in ['select_ride_empty', 'help']) {
      await _pages[page]!(tester, lookCases.first);
      final [edge, _, below] = await topColors(tester);
      expect(edge, RiderLook.sky, reason: page);
      expect(below.b, greaterThan(below.r), reason: '$page $below');
    }
  });
}
