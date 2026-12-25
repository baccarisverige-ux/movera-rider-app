import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';

import 'payment_screen_fakes.dart';

/// Owner 2026-12-25, animation A on the page: only the row "Paying as"
/// moves; Movera balance and Payment methods stand still, Receipts fades.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('everything else stands still; Receipts fades', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = Harness(
      business: true,
      balance: const Money(14700),
      defaults: ProfilePaymentDefaults(
        personal: PaymentDefault.fromBrand('cash'),
        business: PaymentDefault.fromBrand('card:pm_visa'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PaymentMethodsBody(
              controller: h.controller,
              receipts: const SizedBox(height: 90, child: Text('RECEIPTS')),
            ),
          ),
        ),
      ),
    );
    await h.controller.load();
    await tester.pumpAndSettle();
    final parts = [
      find.byKey(const ValueKey('payment-methods-heading')),
      find.byKey(const ValueKey('payment-row-cash')),
      find.byKey(const ValueKey('payment-row-card:pm_visa')),
    ];
    // A method was just saved: its line is there too.
    await tester.tap(parts[1]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-saved-default')), findsOneWidget);
    final places = [for (final part in parts) tester.getRect(part)];

    final receipts = find.text('RECEIPTS');
    expect(receipts, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('paying-as-switch')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect([for (final part in parts) tester.getRect(part)], places);
      if (i == 3) {
        expect(receipts, findsOneWidget, reason: 'it fades');
        final fade = tester.widget<FadeTransition>(
          find
              .ancestor(of: receipts, matching: find.byType(FadeTransition))
              .first,
        );
        expect(fade.opacity.value, inExclusiveRange(0, 1));
      }
    }
    await tester.pumpAndSettle();
    expect(receipts, findsNothing);
    // The line about the other profile is gone, its room stays.
    expect(find.byKey(const ValueKey('payment-saved-default')), findsNothing);
    expect([for (final part in parts) tester.getRect(part)], places);
    expect(h.businessSaves, [false]);
  });
}
