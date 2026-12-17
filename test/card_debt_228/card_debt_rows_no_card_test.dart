import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/wallet/presentation/card_debt_rows.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P3 step 8 (Fable; contract v0.18.228 debtWallet.texts.payNowNoCard): Pay
/// now reads saved cards only through SavedCardsController. With none (the
/// release store today: nothing writes a card) the row shows the plain line
/// payNowNoCard and NO Pay now button; with a saved card (the demo store), the
/// button.
WalletCardDebt get _debt => WalletCardDebt(
  total: const Money(18000, 'SEK'),
  debts: [
    CardDebt(
      tripId: 'trp_a',
      amount: const Money(18000, 'SEK'),
      status: CardDebtStatus.nextPayment,
      createdAt: DateTime.utc(2026, 12, 10, 8),
    ),
  ],
);

Future<void> _pump(WidgetTester tester, SavedCardsStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: CardDebtRows(
          cardDebt: _debt,
          onChanged: () {},
          savedCards: SavedCardsController(store: store),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));

  testWidgets('no saved card (release store empty): the plain line, no button', (
    tester,
  ) async {
    await _pump(tester, MemorySavedCardsStore());
    expect(find.byKey(const ValueKey('card-debt-pay-trp_a')), findsNothing);
    expect(find.text('Pay now'), findsNothing);
    expect(
      find.text(
        'Add a card to pay this now. It is also taken with your next ride paid by card.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a saved card (demo store): Pay now, no plain line', (
    tester,
  ) async {
    await _pump(tester, const DemoSavedCardsStore());
    expect(find.byKey(const ValueKey('card-debt-pay-trp_a')), findsOneWidget);
    expect(find.text('Pay now'), findsOneWidget);
    expect(find.textContaining('Add a card to pay this now'), findsNothing);
  });

  testWidgets('an expired card only counts as none', (tester) async {
    await _pump(
      tester,
      MemorySavedCardsStore([
        const SavedCard(
          id: 'pm_old',
          brand: 'visa',
          last4: '1111',
          expMonth: 1,
          expYear: 2020,
          holder: '',
        ),
      ]),
    );
    expect(find.text('Pay now'), findsNothing);
  });
}
