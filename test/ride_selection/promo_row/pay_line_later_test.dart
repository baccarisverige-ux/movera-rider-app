// The payment line, on a ride now and on a ride booked for later. For later
// a rule text ("Free change and cancel ...") stands at the top of the payment
// part; at the low stop the line stands lower than above it, and once ran
// through that text. The order is always: the chosen car's frame, the line,
// the text, the payment row.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import '../r5/r5_harness.dart';
import '../real_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final later in [false, true]) {
    for (final promo in [false, true]) {
      for (final (size, top, bottom, scale, language) in const [
        (Size(402, 874), 62.0, 34.0, 1.0, 'en'),
        (Size(402, 874), 62.0, 34.0, 2.0, 'sv'),
        (Size(320, 568), 20.0, 0.0, 1.0, 'sv'),
        (Size(320, 568), 20.0, 0.0, 1.0, 'fr'),
        (Size(320, 568), 20.0, 0.0, 2.0, 'fr'),
      ]) {
        testWidgets('${later ? 'later' : 'now'}, ${size.width.round()} wide, '
            'text x$scale, $language, promotion $promo: frame, line, text, '
            'payment; nothing through anything', (t) async {
          final selection = await pumpV38(
            t,
            size: size,
            top: top,
            bottom: bottom,
            textScale: scale,
            language: language,
            promotion: promo,
            quotes: promo
                ? V38DemoQuotes(discountMinor: 2590)
                : R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
          );
          if (later) {
            selection.scheduleFor(DateTime.now().add(const Duration(days: 1)));
            // The date picker's answer rebuilds the screen.
            t.element(find.byType(SelectRide)).markNeedsBuild();
          }
          await v38Frames(t, 20);
          final rule = find.byKey(const ValueKey('select-ride-free-rule'));
          final line = find.byKey(const ValueKey('select-ride-pay-line'));
          final pay = find.byKey(const ValueKey('select-ride-pay-name'));
          expect(rule, later ? findsOneWidget : findsNothing);
          void order(String where) {
            final at = t.getRect(line).bottom;
            // At large text the empty top of the name's line box grows (the
            // letters begin about 14 pt under it at x2).
            final payTop = t.getRect(pay).top + (scale - 1) * 6;
            expect(at, lessThanOrEqualTo(payTop), reason: '$where: line, pay');
            if (!later) return;
            final text = t.getRect(rule);
            expect(
              at,
              lessThanOrEqualTo(text.top - 1),
              reason: '$where: line, text',
            );
            expect(
              text.bottom,
              lessThanOrEqualTo(t.getRect(pay).top + 0.5),
              reason: '$where: text, pay',
            );
          }

          for (final stop in ['full', 'middle', 'low']) {
            await v38JumpTo(t, stop);
            order(stop);
          }
          await v38Frames(t, 25);
          final card = v38ListTileRect(t, v38ChosenId(t));
          // Not on 320 x 568 with double text for later: there the rule text
          // alone fills the screen and the car has no room, as before the
          // line (main dcf55d6a: the card's top at -54).
          if (!(later && size.width == 320 && scale == 2)) {
            expect(
              card.bottom,
              lessThanOrEqualTo(t.getRect(line).bottom + 0.5),
              reason: 'low: frame, line',
            );
            final list = find.byKey(const ValueKey('select-ride-list-stack'));
            expect(
              card.top,
              greaterThan(t.getRect(list).top),
              reason: 'low: the frame is whole under the sheet\'s top',
            );
          }
          final finger = await t.startGesture(
            t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))),
          );
          for (var i = 0; i < 40; i++) {
            await finger.moveBy(const Offset(0, -8));
            await t.pump();
            order('dragging $i');
          }
          await finger.up();
          await v38Frames(t, 40);
          await v38Close(t);
        });
      }
    }
  }
}
