import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/presentation/pay_with_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const visa = SavedCard(
    id: 'c1',
    brand: 'visa',
    last4: '4242',
    expMonth: 8,
    expYear: 2028,
    holder: 'Anna Berg',
  );

  Widget brandMark(String brand) =>
      SizedBox(key: ValueKey('mark-$brand'), width: 42, height: 38);

  Future<void> pumpPayWith(
    WidgetTester tester, {
    required List<PayWithMethod> methods,
    String? selected,
  }) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => PayWithPage.open(
                  context,
                  methods: methods,
                  selectedBrand: selected,
                  walletBalance: 0,
                  promotion: null,
                  brandMark: brandMark,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(PayWithPage), findsOneWidget);
  }

  testWidgets('saved cards are rows with brand mark, expiry and radio', (
    tester,
  ) async {
    final methods = [
      const PayWithMethod(brand: 'google', name: 'Google Pay', detail: 'Pays'),
      PayWithMethod(
        brand: visa.methodBrand,
        name: visa.displayName,
        detail: 'Expires ${visa.expiryLabel}',
      ),
      const PayWithMethod(
        brand: 'cards',
        name: 'Card',
        detail: 'Visa, Mastercard',
      ),
      const PayWithMethod(brand: 'cash', name: 'Cash', detail: 'Cash'),
    ];
    String? popped;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await PayWithPage.open(
                context,
                methods: methods,
                selectedBrand: 'card:c1',
                walletBalance: 0,
                promotion: null,
                brandMark: brandMark,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Visa •••• 4242'), findsOneWidget);
    expect(find.text('Expires 08/28'), findsOneWidget);
    expect(find.byKey(const ValueKey('mark-card:c1')), findsOneWidget);
    // The generic Card row hides once a card is saved.
    expect(find.text('Visa, Mastercard'), findsNothing);
    // The saved card is the selected one.
    final row = find.byKey(const ValueKey('pay-with-card:c1'));
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('pay-with-cash')));
    await tester.pumpAndSettle();
    expect(popped, 'cash');
  });

  testWidgets('without saved cards the generic Card row stays', (tester) async {
    await pumpPayWith(
      tester,
      methods: const [
        PayWithMethod(brand: 'cards', name: 'Card', detail: 'Visa, Mastercard'),
        PayWithMethod(brand: 'cash', name: 'Cash', detail: 'Cash'),
      ],
      selected: 'cash',
    );
    expect(find.text('Card'), findsOneWidget);
    expect(find.text('Visa, Mastercard'), findsOneWidget);
    // Fable plan step 16 (owner order): no in-app card form to add one.
    expect(find.text('Add payment method'), findsNothing);
  });
}
