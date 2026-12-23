// L-PIN-COVERED-320 (JOBS-2026-12-23 G), the airport part: on 320 x 568
// the airport sheet overflowed by 9 pt at its lowest height (seen in the
// job 18 proof, not changed then). At every height the sheet can take, on
// the small phone, nothing overflows and Confirm is whole inside the sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';

import 'airport_terminal_test.dart' show airportFromFixture, standInMap;

void main() {
  for (final id in const ['ARN', 'CDG']) {
    testWidgets('$id on 320 x 568: no overflow from the lowest to the '
        'highest sheet', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: AirportTerminalPage(
            airport: airportFromFixture(id),
            mapBuilder: standInMap,
          ),
        ),
      );
      await t.pumpAndSettle();
      final problems = <String>[];
      void look(String where) {
        final e = t.takeException();
        if (e != null) {
          problems.add('$where: ${e.toString().split('\n').first}');
        }
        final sheet = t.getRect(find.byKey(const ValueKey('airport-sheet')));
        final confirm = t.getRect(
          find.byKey(const ValueKey('airport-confirm')),
        );
        if (confirm.bottom > sheet.bottom + 0.5 || confirm.top < sheet.top) {
          problems.add('$where: Confirm $confirm outside the sheet $sheet');
        }
      }

      look('open');
      // Down to the lowest height, then up to the highest, in steps.
      for (var i = 0; i < 8; i++) {
        await t.drag(
          find.byKey(const ValueKey('airport-sheet-handle')),
          const Offset(0, 20),
        );
        await t.pump();
        look('down $i');
      }
      for (var i = 0; i < 16; i++) {
        await t.drag(
          find.byKey(const ValueKey('airport-sheet-handle')),
          const Offset(0, -20),
        );
        await t.pump();
        look('up $i');
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
