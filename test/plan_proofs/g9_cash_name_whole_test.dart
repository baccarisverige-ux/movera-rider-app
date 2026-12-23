// G9 (L-RIDE-CASH-NAME-CUT): on Choose a ride the pay row's line "Cash or
// card to the driver" ended in "…" at large text. It must show whole up to
// the largest text size, 3.12, in en, fr and sv, at 320, 375, 390 and
// 402 pt ("Espèces ou carte au chauffeur" was cut at 375 pt even at
// normal text). Layout only: the words are not changed.
//
// D17 (H's proposal, session A 19:28): below text 1.6 the line shows whole
// (G9); from 1.6 (the app's large text) it stays one line as on main (the
// chosen ride and its price stay in view) and the method's NAME is whole
// instead. Changed cases: text 2.0 and 3.12 (one line + name whole, not
// "line whole"); 1.0 and 1.3 unchanged. No case dropped.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/pay_row_d7_harness.dart';
import '../ride_selection/real_fonts.dart';

void main() {
  // The real fonts: Ahem draws every letter as a 1 em box.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final language in const ['en', 'fr', 'sv']) {
    for (final size in const [
      Size(320, 568),
      Size(375, 812),
      Size(390, 844),
      Size(402, 874),
    ]) {
      for (final scale in const [1.0, 1.3, 2.0, 3.12]) {
        testWidgets(
          scale < 1.6
              ? 'G9: pay in car line whole ($language, '
                    '${size.width.toInt()} pt, text $scale)'
              : 'G9 from 1.6 as on main: pay in car line one line, the name '
                    'whole ($language, ${size.width.toInt()} pt, text $scale)',
          (tester) async {
            await pumpPayRow(
              tester,
              PayRowState.payInCar,
              size: size,
              textScale: scale,
              language: language,
            );
            L10n.use(language);
            final words = L10n.current.payInCarCashOrCard;
            final line = payRowPart('subline');
            expect(line, findsOneWidget);
            expect(tester.widget<Text>(line).data, words);
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: line, matching: find.byType(RichText)),
            );
            if (scale < 1.6) {
              expect(
                paragraph.didExceedMaxLines,
                isFalse,
                reason: '"$words" is cut',
              );
            } else {
              // Main's rule from 1.6: one line under the name, the name whole.
              expect(tester.widget<Text>(line).maxLines, 1);
              expect(
                paragraph.size.height,
                lessThan(paragraph.preferredLineHeight * 1.5),
              );
              final name = tester.renderObject<RenderParagraph>(
                find.descendant(
                  of: payRowPart('name'),
                  matching: find.byType(RichText),
                ),
              );
              expect(name.didExceedMaxLines, isFalse, reason: 'name cut');
            }
            if (scale == 1.0) {
              // Normal text: the row keeps its 63 pt (the footer's 142).
              expect(
                tester.getSize(payRowPart('subline').first).height,
                lessThanOrEqualTo(31),
              );
              expect(
                tester
                    .getSize(find.byKey(const ValueKey('select-ride-payment')))
                    .height,
                63,
              );
            }
            expect(tester.takeException(), isNull);
            await v38Close(tester);
          },
        );
      }
    }
  }
}
