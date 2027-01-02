// CHOOSE-RIDE-REDESIGN R-5 (2), owner rule: the selected row has no time,
// so the map pins and the top bar show no time, the label only.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import 'r5_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('no row time: pins and top bar carry the words only', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      ids: const ['a', 'b'],
      quotes: R5Quotes(),
    );
    expect(r5RowMinutes(tester, selection.selectedRideId), isNull);
    final labels = r5Labels(tester);
    expect(labels.pickupPin, 'Pickup');
    expect(labels.dropoffPin, 'Drop-off');
    expect(labels.pickupPinIsWord, isTrue);
    expect(labels.dropoffPinIsWord, isTrue);
    expect(labels.topBarPickup, 'Pickup');
    expect(labels.topBarDropoff, 'Drop-off');
    await v38Close(tester);
  });

  test('no time in, no time out (every language)', () {
    for (final code in L10n.codes) {
      L10n.use(code);
      final l10n = L10n.current;
      final labels = selectRideRouteLabels(l10n, arrival: '23:48');
      expect(labels.pickupPin, l10n.topBarPickup);
      expect(labels.dropoffPin, l10n.topBarDropoff);
      expect(labels.topBarPickup, l10n.topBarPickup);
      expect(labels.topBarDropoff, l10n.topBarDropoff);
      expect(labels.topBarPickup, isNot(contains(RegExp(r'\d'))));
    }
    L10n.use('en');
  });

  test('sheet down: the pins carry the words, the top bar the time', () {
    L10n.use('en');
    final labels = selectRideRouteLabels(
      L10n.current,
      minutes: 6,
      arrival: '23:48',
      tripMinutes: 9,
      sheetDown: true,
    );
    expect(labels.pickupPin, 'Pickup');
    expect(labels.dropoffPin, 'Drop-off');
    expect(labels.topBarPickup, 'Pickup · arrive in 6 min');
    expect(labels.topBarDropoff, 'Drop-off · arrive in 15 min');
  });
}
