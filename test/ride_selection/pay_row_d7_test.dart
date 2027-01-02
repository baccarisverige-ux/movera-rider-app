// Payment screens D-7 (owner pictures 6a / 6b / 6e / 6f, Rules
// mockups/payments-2026-12-15/SPEC.md "Category screen bottom row"): the pay
// row on Choose a ride is the logo, the method's name with a DOWN arrow, its
// sub-line ("Tap to change" for a card or Apple Pay) and the Personal /
// Business chip on the RIGHT. A tap on the row or on the chip opens the full
// Payment screen (no "Ride as" pop-up, no profile switch in the row).
//
// Fail-before on the P2c base (3767f27, #816 + #810): the row is pay row C
// (a profile switch on the LEFT, "Personal" / "Pay in car" / "With cash,
// card or digital wallet", a right chevron) and a card / Apple Pay row
// shows its detail and a right chevron, no chip.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/movera_credit_tile.dart';
// New rider design (owner 2027-01-02): the flat green note, for the old sticker.
import 'package:movera_rider/shared/rider_look/rider_flat_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'pay_row_d7_harness.dart';

/// name, sub-line per language and state (6a / 6b / 6e / 6f).
const _texts = <String, Map<PayRowState, (String, String)>>{
  'en': {
    PayRowState.payInCar: ('Pay in car', 'Cash or card to the driver'),
    PayRowState.visaBusiness: ('Visa •••• 4242', 'Tap to change'),
    PayRowState.applePay: ('Apple Pay', 'Tap to change'),
    PayRowState.creditFirst: (
      'Movera credit',
      '120,00 kr used first, rest Pay in car',
    ),
  },
  'sv': {
    PayRowState.payInCar: ('Betala i bilen', 'Kontant eller kort till föraren'),
    PayRowState.visaBusiness: ('Visa •••• 4242', 'Tryck för att ändra'),
    PayRowState.applePay: ('Apple Pay', 'Tryck för att ändra'),
    PayRowState.creditFirst: (
      'Movera-kredit',
      '120,00 kr används först, resten Betala i bilen',
    ),
  },
  'fr': {
    PayRowState.payInCar: ('Payer à bord', 'Espèces ou carte au chauffeur'),
    PayRowState.visaBusiness: ('Visa •••• 4242', 'Touchez pour modifier'),
    PayRowState.applePay: ('Apple Pay', 'Touchez pour modifier'),
    PayRowState.creditFirst: (
      'Crédit Movera',
      "120,00 kr utilisé d'abord, le reste Payer à bord",
    ),
  },
};

Finder get _row => find.byKey(kPay);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  void expectLogo(WidgetTester tester, PayRowState state) {
    final logo = payRowPart('logo');
    expect(logo, findsOneWidget, reason: 'logo tile');
    final inside = switch (state) {
      PayRowState.payInCar => find.byType(RiderFlatIcon),
      PayRowState.visaBusiness => find.byWidgetPredicate(
        (w) => w is BrandMarkTile && w.brand == 'visa',
      ),
      PayRowState.applePay => find.byWidgetPredicate(
        (w) => w is BrandMarkTile && w.brand == 'apple_pay',
      ),
      PayRowState.creditFirst => find.byType(MoveraCreditTile),
    };
    expect(find.descendant(of: logo, matching: inside), findsOneWidget);
    // Every logo is the 30 × 30 tile (SPEC: all logos same size).
    final size = tester.getSize(logo);
    expect(size.width, closeTo(30, 0.5));
    expect(size.height, closeTo(30, 0.5));
  }

  for (final lang in const ['en', 'sv', 'fr']) {
    for (final state in PayRowState.values) {
      testWidgets('D-7 ${state.name} ($lang): logo, name + down arrow, '
          'sub-line, chip on the right', (tester) async {
        await pumpPayRow(tester, state, language: lang);
        expect(_row, findsOneWidget);
        expectLogo(tester, state);
        final (name, line) = _texts[lang]![state]!;
        expect(tester.widget<Text>(payRowPart('name')).data, name);
        expect(tester.widget<Text>(payRowPart('subline')).data, line);
        final arrow = payRowPart('arrow');
        expect(tester.widget<Icon>(arrow).icon, Icons.keyboard_arrow_down);
        // The arrow follows the name; no right chevron any more.
        expect(
          tester.getRect(arrow).left,
          greaterThanOrEqualTo(tester.getRect(payRowPart('name')).left),
        );
        expect(
          find.descendant(
            of: _row,
            matching: find.byIcon(Icons.chevron_right_rounded),
          ),
          findsNothing,
        );
        // The chip on the RIGHT, the rider's profile (blue for Business).
        final chip = find.descendant(
          of: _row,
          matching: find.byType(RideProfileChip),
        );
        expect(chip, findsOneWidget);
        final business = state == PayRowState.visaBusiness;
        expect(
          find.byKey(
            ValueKey(
              business
                  ? 'ride-profile-chip-business'
                  : 'ride-profile-chip-personal',
            ),
          ),
          findsOneWidget,
        );
        expect(
          tester.getRect(chip).left,
          greaterThan(tester.getRect(payRowPart('subline')).left),
        );
        // No profile switch and no light-blue card any more (6b is white).
        expect(find.byKey(const ValueKey('ride-profile-switch')), findsNothing);
        expect(
          find.byKey(const ValueKey('select-ride-pay-card')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await v38Close(tester);
      });
    }
  }

  // Owner 2026-12-25: the chip switches the profile instead
  // (choose_ride_direct_switch_test.dart).
  for (final target in const ['row']) {
    testWidgets('D-7: a tap on the $target opens the full Payment screen '
        '(no "Ride as" pop-up)', (tester) async {
      await pumpPayRow(tester, PayRowState.payInCar);
      await tester.tap(payRowPart('name'));
      await v38Frames(tester, 10);
      expect(find.byType(PaymentScreenPage), findsOneWidget);
      expect(find.text('Ride as'), findsNothing);
      await v38Close(tester);
    });
  }

  testWidgets('D-7 Business flag OFF: no chip (no dead "Personal" control); '
      'the rest of the row as 6a', (tester) async {
    await pumpPayRow(tester, PayRowState.payInCar, businessFlag: false);
    expect(find.byType(RideProfileChip), findsNothing);
    expect(find.text('Business'), findsNothing);
    expect(tester.widget<Text>(payRowPart('name')).data, 'Pay in car');
    expectLogo(tester, PayRowState.payInCar);
    await v38Close(tester);
  });

  testWidgets('D-7: the rider owes (J10) — no Movera credit row; the ride '
      'method shows as today', (tester) async {
    await pumpPayRow(tester, PayRowState.creditFirst, owes: true);
    expect(tester.widget<Text>(payRowPart('name')).data, 'Pay in car');
    expect(find.byType(MoveraCreditTile), findsNothing);
    await v38Close(tester);
  });

  testWidgets('D-7: the credit switch off or no balance — the method row, '
      'never "Movera credit"', (tester) async {
    final selection = await pumpPayRow(tester, PayRowState.payInCar);
    expect(selection.useWalletFirst, isFalse);
    expect(find.byType(MoveraCreditTile), findsNothing);
    expect(tester.widget<Text>(payRowPart('name')).data, 'Pay in car');
    await v38Close(tester);
  });

  for (final lang in const ['en', 'sv', 'fr']) {
    for (final state in PayRowState.values) {
      testWidgets('D-7 320 pt × 1.3 text ($lang, ${state.name}): no overflow, '
          'the chip never clips, Select and the calendar as before', (
        tester,
      ) async {
        await pumpPayRow(
          tester,
          state,
          language: lang,
          size: const Size(320, 568),
          top: 20,
          bottom: 0,
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
        final chip = find.descendant(
          of: _row,
          matching: find.byType(RideProfileChip),
        );
        expect(chip, findsOneWidget);
        expect(tester.getRect(chip).right, lessThanOrEqualTo(320));
        expect(tester.getRect(chip).left, greaterThanOrEqualTo(0));
        expect(find.byKey(const ValueKey('select-ride-book')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('select-ride-book-later-square')),
          findsOneWidget,
        );
        await v38Close(tester);
      });
    }
  }

  // Fable P2 fix on 6cb8001 (owner rule: match the pictures exactly): the
  // chip is drawn at picture 6a's size (dense, about 25 pt, thin outline)
  // and its tap target stays at least 44 pt. 6f's whole line is checked in
  // pay_row_d7_goldens_test.dart (real fonts).
  testWidgets('D-7: the chip at the picture size (about 25 pt, a '
      'pill) with a tap target of at least 44 pt', (tester) async {
    await pumpPayRow(tester, PayRowState.payInCar);
    final chip = find.byKey(const ValueKey('ride-profile-chip-personal'));
    final rect = tester.getRect(chip);
    expect(rect.height, inInclusiveRange(24, 27));
    // Rider look (owner 2026-12-24): a grey pill without a line.
    expect(tester.widget<Material>(chip).shape, const StadiumBorder());
    final area = find.byKey(const ValueKey('ride-profile-chip-tap-area'));
    expect(area, findsOneWidget);
    expect(tester.getSize(area).height, greaterThanOrEqualTo(44));
    // A tap just below the outline (inside the 44 pt target) switches too.
    await tester.tapAt(Offset(rect.center.dx, rect.bottom + 6));
    await v38Frames(tester, 10);
    expect(find.byType(PaymentScreenPage), findsNothing);
    expect(
      find.byKey(const ValueKey('ride-profile-chip-business')),
      findsOneWidget,
    );
    await v38Close(tester);
  });
}
