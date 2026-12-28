import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';

/// The two letters of a language stay inside their little frame, at double
/// text size too (found by the tapping machine, 2026-12-24).
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final scale in const [1.0, 1.5, 2.0, 2.5, 3.12]) {
    testWidgets('the letters fit their frame at text $scale', (tester) async {
      await pumpMoveraScreen(
        tester,
        const SignIn(),
        viewport: const Size(390, 844),
        textScale: scale,
        locale: const Locale('en'),
      );
      Future<void> frames() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await frames();
      await tester.tap(find.byKey(const ValueKey('auth-language')));
      await frames();
      for (final code in const ['en', 'sv', 'fr']) {
        final letters = find.descendant(
          of: find.byKey(ValueKey('auth-language-$code')),
          matching: find.text(code.toUpperCase()),
        );
        final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: letters, matching: find.byType(RichText)),
        );
        // One line, whole: no letter is broken off or cut.
        expect(
          text.size.width,
          greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
          reason: code,
        );
        final frame = tester.getRect(
          find.ancestor(of: letters, matching: find.byType(Container)).first,
        );
        final shown = tester.getRect(letters);
        expect(frame.expandToInclude(shown), frame, reason: code);
        if (scale == 1) expect(shown.height, lessThan(24));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });
  }
  tearDown(() => L10n.use('en'));
}
