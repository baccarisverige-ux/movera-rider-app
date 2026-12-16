import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/payments/presentation/pay_with_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable plan step 16 (owner order): the demo Add card form is gone. In demo
/// mode "Add payment method" opens no card form (there is no text field to
/// type a card number or CVC into), and the demo shows one fixed fake saved
/// card instead (Visa •••• 4242).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const fakeCard = 'Visa •••• 4242';

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// Taps every "add a card / payment method" entry that is on screen and
  /// checks that none opens a field to type into.
  Future<void> tapEveryAddEntry(WidgetTester tester) async {
    for (final text in [L10n.current.addPaymentMethod, L10n.current.addCard]) {
      final entry = find.text(text);
      if (entry.evaluate().isEmpty) continue;
      await tester.ensureVisible(entry.first);
      await tester.tap(entry.first);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing, reason: text);
    }
    expect(find.byType(EditableText), findsNothing);
  }

  test('this suite runs in demo mode', () {
    expect(AppScope.instance.environment.flavor, AppFlavor.demo);
  });

  testWidgets('Payments tab (demo): the fixed fake card, no card form', (
    tester,
  ) async {
    tallView(tester);
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pumpAndSettle();
    await tapEveryAddEntry(tester);
    expect(find.text(fakeCard), findsOneWidget);
  });

  testWidgets('Pay with (demo): the fixed fake card, no card form', (
    tester,
  ) async {
    tallView(tester);
    final cards = AppScope.instance.savedCards;
    await cards.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => PayWithPage.open(
              context,
              methods: [
                for (final card in cards.list())
                  PayWithMethod(
                    brand: card.methodBrand,
                    name: card.displayName,
                    detail: card.expiryLabel,
                  ),
                const PayWithMethod(brand: 'cash', name: 'Cash', detail: ''),
              ],
              selectedBrand: 'cash',
              walletBalance: 0,
              promotion: null,
              brandMark: (_) => const SizedBox(width: 24, height: 24),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tapEveryAddEntry(tester);
    expect(find.text(fakeCard), findsOneWidget);
    expect(cards.list().map((c) => c.displayName), [fakeCard]);
  });
}
