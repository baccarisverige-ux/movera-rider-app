// Owner 2026-12-12: the live "Business" row on Choose a ride is category
// id `premium`; it shows the briefcase after the time, as `business` does.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

Finder _feature(String id) => find.descendant(
  of: find.byKey(const ValueKey('select-ride-list')),
  matching: find.byKey(
    ValueKey('select-ride-feature-$id'),
    skipOffstage: false,
  ),
  skipOffstage: false,
);

IconData? _iconOf(WidgetTester tester, String id) {
  final found = _feature(id);
  if (found.evaluate().isEmpty) return null;
  return tester.widget<Icon>(found.first).icon;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('premium (the live Business row) shows the briefcase; '
      'business, priority, pet and wheelchair keep theirs; others none', (
    tester,
  ) async {
    const ids = [
      'economy',
      'premium',
      'business',
      'priority',
      'pet',
      'wheelchair',
      'comfort',
    ];
    await pumpV38(tester, ids: ids, names: const {'premium': 'Business'});
    await v38JumpTo(tester, 'high');
    expect(_iconOf(tester, 'premium'), Icons.business_center_rounded);
    expect(_iconOf(tester, 'business'), Icons.business_center_rounded);
    expect(_iconOf(tester, 'priority'), Icons.bolt_rounded);
    expect(_iconOf(tester, 'pet'), Icons.pets_rounded);
    expect(_iconOf(tester, 'wheelchair'), Icons.accessible_rounded);
    expect(_iconOf(tester, 'economy'), isNull);
    expect(_iconOf(tester, 'comfort'), isNull);
    await v38Close(tester);
  });

  testWidgets('at 320 pt the premium row keeps the same height as a row '
      'without an icon', (tester) async {
    await pumpV38(
      tester,
      size: const Size(320, 568),
      top: 20,
      bottom: 0,
      ids: const ['economy', 'premium', 'comfort'],
      names: const {'premium': 'Business'},
    );
    await v38JumpTo(tester, 'full');
    // Same as Comfort (no icon; economy is the chosen row, drawn taller).
    // New rider design (owner 2027-01-02): 82 at the middle stop, 102 at full.
    final premium = v38ListTileRect(tester, 'premium').height;
    expect(premium, v38ListTileRect(tester, 'comfort').height);
    expect(premium, 102);
    expect(tester.takeException(), isNull, reason: 'no overflow');
    await v38Close(tester);
  });
}
