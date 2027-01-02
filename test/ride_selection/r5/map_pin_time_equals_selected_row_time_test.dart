// CHOOSE-RIDE-REDESIGN R-5 (2): the map's pickup pin carries the selected
// row's time, never a time of its own.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import 'r5_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('pickup pin = the selected row\'s minutes; top bar too', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      ids: const ['a', 'b', 'c'],
      quotes: R5Quotes(etaMinutes: const {'a': 4, 'b': 7, 'c': 11}),
    );
    final id = selection.selectedRideId;
    final row = r5RowMinutes(tester, id);
    expect(row, isNotNull);
    final minutes = int.parse(RegExp(r'\d+').firstMatch(row!)!.group(0)!);
    final labels = r5Labels(tester);
    expect(labels.pickupPin, '$minutes\nmin');
    expect(labels.pickupPinIsWord, isFalse);
    expect(labels.topBarPickup, 'Pickup · arrive in $minutes min');
    await v38Close(tester);
  });
}
