// RIDER-CHOOSE-RIDE-V38 step 4 (promo case DEMO, plan section 6): on the
// real server nothing changes: no promotion line and no crossed price when
// the quote has no discount (promotions off, no discountMinor).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('no promotion line and no crossed price without a discount '
      '(the contract wire: promotions off, no discountMinor)', (tester) async {
    await pumpV38(tester);
    expect(find.textContaining('promotion applied'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key! as ValueKey).value}'.startsWith('select-ride-old-price'),
      ),
      findsNothing,
    );
    await v38Close(tester);
  });
}
