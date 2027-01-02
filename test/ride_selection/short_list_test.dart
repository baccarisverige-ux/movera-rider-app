// Owner 2026-12-23: never an empty space between the end of the car list and
// the payment part. With few cars the sheet ends where the list ends, at the
// middle and at the full stop and everywhere between them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'r5/r5_harness.dart';
import 'real_fonts.dart';

const _all = ['a', 'b', 'c', 'd', 'e'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final still in [false, true]) {
    for (final later in [false, true]) {
      for (var cars = 1; cars <= _all.length; cars++) {
        testWidgets('$cars cars, ${later ? 'later' : 'now'}'
            '${still ? ', reduced motion' : ''}: no empty space under the '
            'last car', (t) async {
          final ids = _all.sublist(0, cars);
          final selection = await pumpV38(
            t,
            ids: ids,
            promotion: false,
            reduceMotion: still,
            quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
          );
          if (later) {
            selection.scheduleFor(DateTime.now().add(const Duration(days: 1)));
            t.element(find.byType(SelectRide)).markNeedsBuild();
            await v38Frames(t, 20);
          }
          final line = find.byKey(const ValueKey('select-ride-pay-line'));
          // The space between the payment line and the last car drawn above
          // it; negative: the list goes on under the payment part.
          double gap() => t.getRect(line).bottom - _end(t);
          for (final id in [ids.first, ids.last]) {
            await v38JumpTo(t, 'full');
            await v38Frames(t, 40);
            // The last of five lies under the payment part: the finger
            // scrolls it into view first.
            await t.ensureVisible(v38ListTile(id));
            await v38Frames(t, 2);
            await t.tap(v38ListTile(id), warnIfMissed: false);
            await v38Frames(t, 60);
            for (final stop in ['full', 'middle']) {
              await v38JumpTo(t, stop);
              await v38Frames(t, 40);
              expect(gap(), lessThan(3), reason: '$stop, chosen $id');
            }
            // By hand, from the middle up and down again.
            final low = v38MiddlePixels(t);
            final high = v38FullPixels(t);
            for (final at in [0.2, 0.4, 0.6, 0.8, 0.9, 0.7, 0.5, 0.3, 0.1]) {
              v38Sheet(t).controller!.jumpTo(
                (low + (high - low) * at) /
                    t.view.physicalSize.height *
                    t.view.devicePixelRatio,
              );
              await t.pump();
              await t.pump();
              expect(gap(), lessThan(3), reason: 'between, at $at, $id');
            }
          }
          expect(v38LowPixels(t), lessThan(v38MiddlePixels(t)));
          expect(v38MiddlePixels(t), lessThanOrEqualTo(v38FullPixels(t)));
          await v38Close(t);
        });
      }
    }
  }
}

/// The bottom of the lowest part of the list: a car, the heading over the cars
/// that follow, or the top-rated row under the last car.
double _end(WidgetTester t) => [
  for (final id in v38RowsSeen(t)) v38ListTileRect(t, id).bottom,
  for (final row
      in find
          .byKey(const ValueKey('top-rated-row'), skipOffstage: false)
          .evaluate())
    t.getRect(find.byWidget(row.widget, skipOffstage: false)).bottom,
  for (final heading
      in find
          .byKey(
            const ValueKey('select-ride-more-options'),
            skipOffstage: false,
          )
          .evaluate())
    t.getRect(find.byWidget(heading.widget, skipOffstage: false)).bottom,
].fold(0, (a, b) => a > b ? a : b);
