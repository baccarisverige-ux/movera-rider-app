import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

/// Owner 2026-12-04 ("Why does the 'Schedule ride' text look bigger than
/// the glass? Keep only ONE word"): every tab label is one word and fits
/// inside the chosen tab's bubble (new rider design 2027-01-02), in every
/// app language, on 360- and 390-wide phones.
/// See the comment where it is used.
const _emPerChar = 0.62;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  for (final lang in ['sv', 'en', 'fr']) {
    for (final size in const [Size(360, 800), Size(390, 844)]) {
      testWidgets('$lang $size: one-word tab labels fit inside the glass', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        L10n.use(lang);
        try {
          await pumpMoveraScreen(
            tester,
            const Home(),
            viewport: size,
            useAppNavigatorKey: true,
            locale: Locale(lang),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final bubble = tester.getRect(
            find.byKey(const ValueKey('home-bar-bubble')),
          );
          final bar = find.byKey(const ValueKey('home-tab-bar-surface'));
          final words = tester
              .widgetList<Text>(
                find.descendant(of: bar, matching: find.byType(Text)),
              )
              .map((w) => w.data!)
              .toList();
          expect(words, hasLength(4));
          for (final word in words) {
            expect(
              word.trim().contains(' '),
              isFalse,
              reason: 'one word: "$word"',
            );
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: bar, matching: find.text(word)),
            );
            // Tests draw text in the square "FlutterTest" font (every glyph
            // is 1 em wide). The app's font is narrower: 0.62 em per
            // character is an upper bound for its capitals + lowercase at
            // this weight (e.g. "Betalning" is about 0.51 em per character).
            final natural =
                paragraph.getMaxIntrinsicWidth(double.infinity) * _emPerChar;
            expect(natural, lessThanOrEqualTo(bubble.width), reason: word);
          }
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
          L10n.use(L10n.fallbackCode);
        }
      });
    }
  }
}
