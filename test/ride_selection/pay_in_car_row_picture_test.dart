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
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

const _texts = <String, (String, String, String)>{
  'en': ('Personal', 'Pay in car', 'With cash, card or digital wallet'),
  'sv': ('Privat', 'Betala i bilen', 'Med kontant, kort eller digital plånbok'),
  'fr': (
    'Personnel',
    'Payer à bord',
    'En espèces, par carte ou portefeuille numérique',
  ),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => L10n.use('en'));

  for (final lang in const ['en', 'sv', 'fr']) {
    for (final width in const [320.0, 390.0]) {
      testWidgets('pay-in-car row C: Personal switch, three texts, '
          'height and arrow kept ($lang, ${width.toInt()} pt)', (tester) async {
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

  // The Personal switch in place of picture S2; no Business slot.
  final toggle = find.descendant(
    of: row,
    matching: find.byKey(const ValueKey('ride-profile-switch')),
  );
  expect(toggle, findsOneWidget);
  expect(
    find.descendant(
      of: row,
      matching: find.byKey(const ValueKey('select-ride-pay-in-car-picture')),
    ),
    findsNothing,
  );
  // Owner 2026-12-10 approved the switch: Personal | Business, both icons
  // shown (was: Business hidden), on the very light grey Personal card.
  expect(
    find.descendant(
      of: toggle,
      matching: find.byKey(const ValueKey('ride-profile-personal')),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: toggle,
      matching: find.byKey(const ValueKey('ride-profile-business')),
    ),
    findsOneWidget,
  );
  // Owner (pay-row-options.png, option A): Personal is the row on white
  // with a thin line drawn over its top (was a #F6F6F7 card).
  final card = tester.widget<AnimatedContainer>(
    find.byKey(const ValueKey('select-ride-pay-card')),
  );
  expect((card.decoration! as BoxDecoration).color, Colors.white);
  expect(card.foregroundDecoration, isNotNull, reason: 'the top line');

  // Texts: three lines, each on one line, and the same arrow.
  final (profile, title, line) = _texts[lang]!;
  final profileText = find.descendant(of: row, matching: find.text(profile));
  final titleText = find.descendant(of: row, matching: find.text(title));
  final lineText = find.descendant(of: row, matching: find.text(line));
  expect(profileText, findsOneWidget);
  expect(titleText, findsOneWidget);
  expect(lineText, findsOneWidget);
  final arrow = find.descendant(
    of: row,
    matching: find.byIcon(Icons.chevron_right_rounded),
  );
  expect(arrow, findsOneWidget);
  // The row keeps its 52 pt (the footer's 131 the sheet stops count on).
  // Exact-v2 mockup (owner after TestFlight 92): the light blue card is 63
  // pt (was 52; the footer is 142), the arrow 12 pt in (was 2).
  final rowRect = tester.getRect(row);
  expect(rowRect.height, 63);
  final arrowRect = tester.getRect(arrow);
  expect(rowRect.right - arrowRect.right, 12);
  for (final text in [profileText, titleText, lineText]) {
    final r = tester.getRect(text);
    expect(r.right, lessThanOrEqualTo(arrowRect.left));
    expect(r.top, greaterThanOrEqualTo(rowRect.top));
    expect(r.bottom, lessThanOrEqualTo(rowRect.bottom));
  }
  // All three start at the same x, right of the switch.
  final x = tester.getTopLeft(titleText).dx;
  expect(tester.getTopLeft(profileText).dx, x);
  expect(tester.getTopLeft(lineText).dx, x);
  final toggleRect = tester.getRect(toggle);
  expect(toggleRect.left, greaterThanOrEqualTo(rowRect.left));
  expect(toggleRect.right, lessThanOrEqualTo(x));
  expect(toggleRect.top, greaterThanOrEqualTo(rowRect.top));
  expect(toggleRect.bottom, lessThanOrEqualTo(rowRect.bottom));
}
