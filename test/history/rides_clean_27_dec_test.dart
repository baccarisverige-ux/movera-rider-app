// Owner 2026-12-27 (APPROVED-rides): the Rides page is white at the top, no
// car drawing, the lighter track with a thin line round the white pill.
// Red before: the car, the darker track and a shadow under the pill.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/rides_tabs.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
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
    expect(
      find.byWidgetPredicate(
        (w) => w is RiderPageHead && w.sticker != null,
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(
      t.widget<RiderPageFrame>(find.byType(RiderPageFrame)).sky.isWhite,
      isTrue,
    );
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
    expect(looks.first.color, const Color(0xFFFAFAFB));
    expect(looks.first.boxShadow, RiderLook.clearTrackLine);
    final chosen = looks.where((l) => l.color == Colors.white).toList();
    expect(chosen, hasLength(1));
    expect(chosen.single.boxShadow, RiderLook.clearPillLine);
  });
}
