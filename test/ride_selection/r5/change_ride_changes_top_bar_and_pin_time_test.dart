// CHOOSE-RIDE-REDESIGN R-5 (2): choosing another ride changes the pin's
// and the top bar's time to that row's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import 'r5_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('another ride: its time on the pin and in the top bar', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      ids: const ['a', 'b'],
      quotes: R5Quotes(etaMinutes: const {'a': 4, 'b': null}),
    );
    expect(selection.selectedRideId, 'a');
    expect(r5Labels(tester).pickupPin, '4\nmin');
    expect(r5Labels(tester).topBarPickup, 'Pickup · arrive in 4 min');

    await tester.tap(find.byKey(const ValueKey('select-ride-tile-b')));
    await v38Frames(tester, 10);
    expect(selection.selectedRideId, 'b');
    // b has no time: the label only, everywhere.
    expect(r5Labels(tester).pickupPin, 'Pickup');
    expect(r5Labels(tester).topBarPickup, 'Pickup');

    await tester.tap(find.byKey(const ValueKey('select-ride-tile-a')));
    await v38Frames(tester, 10);
    expect(r5Labels(tester).pickupPin, '4\nmin');
    expect(r5Labels(tester).topBarPickup, 'Pickup · arrive in 4 min');
    await v38Close(tester);
  });
}
