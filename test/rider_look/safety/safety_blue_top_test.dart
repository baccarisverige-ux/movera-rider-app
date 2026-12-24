// The owner's condition (2026-12-24): on the six safety pages the blue goes
// behind the clock up to the very edge, also while the page is pulled down
// or scrolled; the driver sheet stands over the map and gets no blue there.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../responsive/responsive_harness.dart';
import '../blue_top.dart';
import 'safety_look_pages.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  blueTopTests(safetyPages, fixedTop: safetyPages.keys.toSet());

  testWidgets('the driver sheet: no blue at the top of the phone', (
    tester,
  ) async {
    topInset(tester, 59);
    await pumpMoveraScreen(
      tester,
      const ArrivedOverMap(),
      viewport: blueTopSize,
    );
    await tester.pumpAndSettle();
    for (final color in await topColors(tester)) {
      // The dimmed map: no more blue in it than red.
      expect((color.b - color.r) * 255, lessThan(5), reason: '$color');
    }
  });
}
