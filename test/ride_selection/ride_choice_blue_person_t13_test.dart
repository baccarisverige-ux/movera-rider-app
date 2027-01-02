// T13 (owner, APPROVED-ride-choice.png): on the ride choice the Personal
// chip's icon and the seat icon after every ride's name are the person of
// line_user.svg, FILLED royal blue #4169E1 (no outline). Nothing else.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/shared/rider_look/rider_person_filled.dart';

import 'choose_ride_v38_harness.dart' show v38Close;
import 'pay_row_d7_harness.dart';
import 'real_fonts.dart';

Iterable<RiderPersonFilled> _persons(Finder of) => find
    .descendant(of: of, matching: find.byType(CustomPaint))
    .evaluate()
    .map((e) => (e.widget as CustomPaint).painter)
    .whereType<RiderPersonFilled>();

void main() {
  // The real letters: with the test's own wide ones the larger names of the
  // new rider design (owner 2027-01-02) leave no room for the seats.
  setUpAll(loadRealFonts);

  testWidgets('the filled person, royal blue, no dark outline', (t) async {
    t.view.physicalSize = const Size(48, 48);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const Center(
        child: RepaintBoundary(
          key: ValueKey('p'),
          child: CustomPaint(
            size: Size.square(48),
            painter: RiderPersonFilled(),
          ),
        ),
      ),
    );
    expect(RiderPersonFilled.royalBlue, const Color(0xFF4169E1));
    await expectLater(
      find.byKey(const ValueKey('p')),
      matchesGoldenFile('goldens/rider_person_filled.png'),
    );
  });

  testWidgets('every ride\'s seat icon is the filled royal blue person', (
    t,
  ) async {
    await pumpPayRow(t, PayRowState.payInCar);
    final seats = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'select-ride-meta-person-',
          ),
    );
    expect(seats, findsAtLeastNWidgets(1));
    for (final seat in seats.evaluate()) {
      final painter = (seat.widget as CustomPaint).painter;
      expect(painter, isA<RiderPersonFilled>(), reason: '${seat.widget.key}');
      expect(
        (painter! as RiderPersonFilled).color,
        RiderPersonFilled.royalBlue,
      );
    }
    await v38Close(t);
  });

  testWidgets('the Personal chip on the ride choice: the filled royal blue '
      'person; Business keeps its sticker', (t) async {
    await pumpPayRow(t, PayRowState.payInCar, business: false);
    final personal = find.byKey(const ValueKey('ride-profile-chip-personal'));
    expect(personal, findsOneWidget);
    expect(_persons(personal).map((p) => p.color), [
      RiderPersonFilled.royalBlue,
    ]);
    await v38Close(t);
  });

  testWidgets('other screens keep their chip as it is (only the ride choice)', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: RideProfileChip(business: false))),
      ),
    );
    await t.pump();
    expect(_persons(find.byType(RideProfileChip)), isEmpty);
  });
}
