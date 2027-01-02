// Owner 2026-11-19: on Choose your ride, the pay-in-car payment row shows the
// picture S2 (banknote, card and phone) straight on the white row, in place
// of the small green tile with a car. Only the picture changes: the row's
// two texts, its arrow, its height and where the texts sit stay as they
// were, at 320 and 390 pt, in en, sv and fr.
//
// Fail-before on main f622cdbc: the row has no S2 picture (it shows the
// green tile with the car icon).
//
// CHOOSE-RIDE-REDESIGN point 5 (deliberate update, Rules/plan/
// CHOOSE-RIDE-REDESIGN-PLAN.md, mockup choose-ride-C-personal-seat-icon.png):
// pay row C replaces picture S2: the Personal switch (Business hidden, Rule
// D), a small blue "Personal", "Pay in car" and "With cash, card or digital
// wallet". The row keeps its 52 pt, its arrow and its tap, at 320 and 390 pt,
// in en, sv and fr.
//
// Exact-v2 mockup (owner after TestFlight 92, deliberate): the row is a
// light blue card, 63 pt tall, the arrow 12 pt from its right edge.
//
// Owner 2026-12-10 (deliberate): the Personal | Business switch shows both
// icons; Personal is the row on white with a thin top line (option A),
// Business the light blue card (#EEF2FC).
//
// Payment screens D-7 (owner picture 6a, deliberate update, Fable P2
// ruling): the pay-in-car row is the green cash logo, "Pay in car" with a
// DOWN arrow over "Cash or card to the driver", and the profile chip on the
// right (no switch, no light-blue card). The row keeps its 63 pt and its tap,
// at 320 and 390 pt, in en, sv and fr.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
// New rider design (owner 2027-01-02): the flat green note, for the old sticker.
import 'package:movera_rider/shared/rider_look/rider_flat_mark.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

const _texts = <String, (String, String)>{
  'en': ('Pay in car', 'Cash or card to the driver'),
  'sv': ('Betala i bilen', 'Kontant eller kort till föraren'),
  'fr': ('Payer à bord', 'Espèces ou carte au chauffeur'),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => L10n.use('en'));

  for (final lang in const ['en', 'sv', 'fr']) {
    for (final width in const [320.0, 390.0]) {
      testWidgets('pay-in-car row (D-7, 6a): cash logo, name + down arrow, '
          'sub-line, chip; height kept ($lang, ${width.toInt()} pt)', (
        tester,
      ) async {
        L10n.use(lang);
        SharedPreferences.setMockInitialValues({});
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        try {
          await pumpMoveraScreen(
            tester,
            const SelectRide(
              pickupAddress: 'Pickup',
              destinationAddress: 'Destination',
              pickupPosition: LatLng(59.3293, 18.0686),
              destinationPosition: LatLng(59.3429, 18.0496),
            ),
            viewport: Size(width, 844),
            locale: Locale(lang),
          );
          for (var i = 0; i < 12; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          _check(tester, lang);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      }, timeout: const Timeout(Duration(minutes: 2)));
    }
  }
}

void _check(WidgetTester tester, String lang) {
  final row = find.byKey(const ValueKey('select-ride-payment'));
  expect(row, findsOneWidget);

  // D-7: no profile switch and no light-blue card in the row any more; the
  // green cash logo in its 30 × 30 tile (was the switch, before that S2).
  expect(find.byKey(const ValueKey('ride-profile-switch')), findsNothing);
  expect(find.byKey(const ValueKey('select-ride-pay-card')), findsNothing);
  final logo = find.descendant(
    of: row,
    matching: find.byKey(const ValueKey('select-ride-pay-logo')),
  );
  expect(logo, findsOneWidget);
  expect(
    find.descendant(of: logo, matching: find.byType(RiderFlatIcon)),
    findsOneWidget,
  );

  // Texts: two lines, each on one line, and the DOWN arrow after the name.
  final (title, line) = _texts[lang]!;
  final titleText = find.descendant(of: row, matching: find.text(title));
  final lineText = find.descendant(of: row, matching: find.text(line));
  expect(titleText, findsOneWidget);
  expect(lineText, findsOneWidget);
  final arrow = find.descendant(
    of: row,
    matching: find.byIcon(Icons.keyboard_arrow_down),
  );
  expect(arrow, findsOneWidget);
  expect(
    find.descendant(
      of: row,
      matching: find.byIcon(Icons.chevron_right_rounded),
    ),
    findsNothing,
  );
  // The row keeps its 63 pt (the footer's 142 the sheet stops count on).
  final rowRect = tester.getRect(row);
  expect(rowRect.height, 63);
  final arrowRect = tester.getRect(arrow);
  expect(arrowRect.left, greaterThanOrEqualTo(tester.getRect(titleText).right));
  for (final text in [titleText, lineText]) {
    final r = tester.getRect(text);
    expect(r.top, greaterThanOrEqualTo(rowRect.top));
    expect(r.bottom, lessThanOrEqualTo(rowRect.bottom));
    expect(r.right, lessThanOrEqualTo(rowRect.right));
  }
  // Both start at the same x, right of the logo.
  final x = tester.getTopLeft(titleText).dx;
  expect(tester.getTopLeft(lineText).dx, x);
  final logoRect = tester.getRect(logo);
  expect(logoRect.left, greaterThanOrEqualTo(rowRect.left));
  expect(logoRect.right, lessThanOrEqualTo(x));
  expect(logoRect.top, greaterThanOrEqualTo(rowRect.top));
  expect(logoRect.bottom, lessThanOrEqualTo(rowRect.bottom));
}
