// Owner 2026-12-27 (APPROVED-rides): the Rides page is white at the top, no
// car drawing. Since 2027-01-02 (NEW-RIDER-DESIGN, picture 14): the calm top,
// the grey track without a line, a soft shadow under the white pill.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/rides_tabs.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';

void main() {
  testWidgets('no car, a white top, the light track; the info button stays', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpMoveraScreen(
      t,
      const RideHistory(),
      viewport: const Size(402, 874),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(RiderStickerIcon, skipOffstage: false), findsNothing);
    expect(find.byType(RiderCalmTopPage), findsOneWidget);
    expect(find.byKey(const ValueKey('rides-info-badge')), findsOneWidget);
    final looks = [
      for (final d in t.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(RidesTabs),
          matching: find.byType(DecoratedBox),
        ),
      ))
        d.decoration as BoxDecoration,
    ];
    expect(RidesTabs.ground, const Color(0xFFF4F5F7));
    final chosen = looks.where((l) => l.color == Colors.white).toList();
    expect(chosen, hasLength(1));
    expect(chosen.single.boxShadow, isNotEmpty);
    expect(chosen.single.border, isNull);
  });
}
