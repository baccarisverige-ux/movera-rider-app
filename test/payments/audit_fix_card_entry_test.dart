import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/pay_with_page.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// FLOW-14: no payment partner holds cards yet, so staging/production must
/// not offer the local Add card form anywhere. Fable plan step 16 (owner
/// order): the form is deleted, so no build (demo included) offers it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpPhone(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pumpAndSettle();
  }

  testWidgets('wallet offers no Add card', (tester) async {
    await pumpPhone(tester, const WalletScreen());
    expect(find.text('Pay in car'), findsOneWidget);
    expect(find.text('Add card'), findsNothing);
  });

  testWidgets('Pay with offers no Add payment method', (tester) async {
    await pumpPhone(
      tester,
      PayWithPage(
        methods: const [
          PayWithMethod(brand: 'cash', name: 'Cash', detail: 'Cash'),
          PayWithMethod(brand: 'cards', name: 'Card', detail: ''),
        ],
        selectedBrand: 'cash',
        walletBalance: 0,
        promotion: null,
        brandMark: (_) => const SizedBox(width: 42, height: 38),
      ),
    );
    expect(find.byKey(const ValueKey('pay-with-add')), findsNothing);
    expect(find.text('Add payment method'), findsNothing);
  });

  test('ride selection drops the generic Card row without a saved card', () {
    final cards = SavedCardsController(store: MemorySavedCardsStore());
    final selection = RideSelectionController(savedCards: cards);
    expect(selection.payments().map((p) => p.brand), isNot(contains('cards')));
  });
}
