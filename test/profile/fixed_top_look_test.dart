// The pages inside Account and Help keep the fixed top of 2026-12-24. Account
// itself has the calm top and the white cards since 2027-01-02: see
// test/rider_look/new_design/konto_design_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

import '../responsive/responsive_harness.dart';

BoxDecoration _top(WidgetTester t, String title) =>
    t
            .widget<Container>(
              find
                  .ancestor(
                    of: find.text(title),
                    matching: find.byType(Container),
                  )
                  .last,
            )
            .decoration!
        as BoxDecoration;

Rect _line(WidgetTester t, Finder row, Color color) => t.getRect(
  find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == color,
    ),
  ),
);

void main() {
  testWidgets('every other fixed top and line row keep their look', (t) async {
    await pumpMoveraScreen(
      t,
      RiderFixedTopPage(
        title: 'Other',
        backLabel: 'Back',
        onBack: () {},
        child: const Padding(
          padding: EdgeInsets.only(top: 200),
          child: Column(children: [RiderLineRow(title: 'Row')]),
        ),
      ),
      viewport: const Size(402, 874),
    );
    await t.pump(const Duration(milliseconds: 300));
    final top = _top(t, 'Other');
    expect((top.gradient! as RiderSky).isWhite, isFalse);
    expect(top.border, isNotNull);
    expect(top.boxShadow, isNotEmpty);
    final line = _line(t, find.byType(RiderLineRow), RiderLook.line);
    expect(line.left, 16);
    expect(line.height, 1);
  });
}
