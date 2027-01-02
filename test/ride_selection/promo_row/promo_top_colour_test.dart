// Owner 2026-12-25: "And promotion top of sheet same color as the top of
// sheet". New rider design (owner 2027-01-02): that colour is white now. One white
// from the upper edge down, with and without the
// promotion row: no white strip, no seam, no other shade. Measured on the
// drawn screen, at every stop and between the stops. (Test data only.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../rider_look/look_harness.dart';
import '../choose_ride_v38_harness.dart';
import '../choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import '../real_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
  });
  tearDown(v38UnpinClock);

  for (final promotion in [false, true]) {
    final name = promotion ? 'with' : 'without';
    testWidgets('$name a promotion: one white from the upper edge down', (
      t,
    ) async {
      await pumpV38(
        t,
        promotion: promotion,
        quotes: V38DemoQuotes(discountMinor: promotion ? 2600 : 0),
      );
      final row = find.byKey(const ValueKey('select-ride-promo-row'));
      expect(row, promotion ? findsOneWidget : findsNothing);
      Future<void> look(String when) async {
        final sheet = 874 - v38SheetPixels(t);
        final top = promotion ? t.getRect(row).top : sheet;
        final at = await paintedPixels(t);
        // Left of the cards and of the words, under the round corner; the
        // thin grey line under the promotion row is approved.
        for (var y = (top + 11).ceilToDouble(); y < top + 100; y++) {
          if (promotion && (y - sheet).abs() < 1.5) continue;
          if (y > 690) break;
          expect(
            at(6, y),
            isPaint(Colors.white),
            reason: '$when, ${y - top} under the edge',
          );
        }
        for (var y = (top + 1).ceilToDouble(); y < top + 11; y++) {
          expect(
            at(50, y),
            isPaint(Colors.white),
            reason: '$when, ${y - top} under the edge',
          );
        }
      }

      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(t, stop);
        await look(stop);
        await precacheShownImages(t);
        await expectLater(
          find.byKey(v38Shot),
          matchesGoldenFile('../goldens/promo_top_${name}_$stop.png'),
        );
      }
      final sheet = v38Sheet(t).controller!;
      for (final part in [0.3, 0.7]) {
        final px =
            v38LowPixels(t) + (v38FullPixels(t) - v38LowPixels(t)) * part;
        sheet.jumpTo(sheet.pixelsToSize(px));
        await v38Frames(t, 3);
        await look('at $part of the way');
      }
      await v38Close(t);
    });
  }
}
