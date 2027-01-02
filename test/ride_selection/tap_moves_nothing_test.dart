// Owner 2026-12-23, after build 158: "when click on a category or select
// category from the down of the list. The list doesn't close by itself."
// A tap on a car changes the frame, the button and nothing else: the sheet
// stays at its stop and the cars stay where they are.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'r5/r5_harness.dart';
import 'real_fonts.dart';

const _step = Duration(microseconds: 16667);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final later in [false, true]) {
    for (final stop in ['full', 'middle']) {
      for (final before in ['fresh', 'after a push']) {
        for (final scroll in [0.0, 60.0]) {
          if (stop == 'middle' && scroll != 0) continue;
          testWidgets('$stop stop, $before, list at $scroll, '
              '${later ? 'later' : 'now'}: a tap on any car in view moves '
              'neither the sheet nor a car', (t) async {
            final selection = await pumpV38(
              t,
              promotion: false,
              quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
            );
            if (later) {
              selection.scheduleFor(
                DateTime.now().add(const Duration(days: 1)),
              );
              t.element(find.byType(SelectRide)).markNeedsBuild();
              await v38Frames(t, 20);
            }
            if (before == 'after a push') {
              await v38JumpTo(t, 'full');
              await t.tap(
                find.byKey(const ValueKey('select-ride-tile-xl')).first,
              );
              await v38Frames(t, 40);
              await v38JumpTo(t, 'middle');
            }
            await v38JumpTo(t, stop);
            final list = t
                .widget<ListView>(
                  find.byKey(const ValueKey('select-ride-list')),
                )
                .controller!
                .position;
            if (stop == 'full') list.jumpTo(scroll);
            await v38Frames(t, 40);
            final pay = t
                .getRect(find.byKey(const ValueKey('select-ride-pay-line')))
                .bottom;
            final edge = t
                .getRect(find.byKey(const ValueKey('select-ride-list-stack')))
                .top;
            Rect name(String id) => t.getRect(
              find.descendant(
                of: find.byKey(const ValueKey('select-ride-list')),
                matching: find.byKey(
                  ValueKey('select-ride-title-$id'),
                  skipOffstage: false,
                ),
                skipOffstage: false,
              ),
            );
            // Every car of which a finger can reach at least 24 pt, also one
            // half under the payment part (decision 199).
            double low(String id) {
              final bottom = v38ListTileRect(t, id).bottom;
              return bottom < pay ? bottom : pay;
            }

            final seen = [
              for (final id in v38RowsSeen(t))
                if (v38ListTileRect(t, id).top >= edge - 12 &&
                    low(id) - v38ListTileRect(t, id).top >= 24)
                  id,
            ];
            expect(seen.length, greaterThan(1));
            for (final id in seen.reversed) {
              if (id == v38ChosenId(t)) continue;
              final sheet = v38SheetPixels(t);
              final where = {for (final s in seen) s: name(s).top};
              await t.tapAt(
                Offset(120, (v38ListTileRect(t, id).top + low(id)) / 2),
              );
              for (var i = 0; i < 70; i++) {
                await t.pump(_step);
                expect(
                  v38SheetPixels(t),
                  closeTo(sheet, 0.5),
                  reason: 'tap on $id, frame $i: the sheet moved',
                );
                for (final s in seen) {
                  // The chosen car's own frame has 2 pt more over the name,
                  // and its texts grow under it: a row is never 30 off.
                  expect(
                    name(s).top,
                    // New rider design (owner 2027-01-02), 08-category-middle.png: at the
                    // middle stop only the chosen car shows its description
                    // and badge (44 pt); they open and close softly.
                    closeTo(where[s]!, stop == 'full' ? 30 : 45),
                    reason: 'tap on $id, frame $i: $s moved',
                  );
                }
              }
              expect(v38ChosenId(t), id);
            }
            await v38Close(t);
          });
        }
      }
    }
  }
}
