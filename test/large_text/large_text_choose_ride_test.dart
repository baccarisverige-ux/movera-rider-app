import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';
import 'large_text_screens.dart';

/// Large text, job C1 (2026-12-22): on "Choose your ride" the Select button
/// is whole and free to tap, the pay row's method is whole, on 320x568 the
/// chosen ride and its price are in view with the sheet low, and every
/// price shown stays on one line, at
/// text 1.0, 2.0 and 3.12, on 320x568, 375x667 and 390x844, in English,
/// Swedish and French. The same check as `1-choose-ride` in
/// large_text_main_path_test.dart (f90ec472), plus the prices; that file's
/// other screens belong to other jobs and are not in this branch.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

/// The price of each ride in the list (not the spoken copy).
final _prices = find.byWidgetPredicate((w) {
  final key = w.key;
  if (key is! ValueKey) return false;
  final value = key.value;
  return value is String &&
      value.startsWith('select-ride-price-') &&
      !value.startsWith('select-ride-price-spoken-');
});

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = true);

  for (final text in textScales) {
    testWidgets(
      '1-choose-ride: button, pay row and prices whole at text $text',
      (tester) async {
        final faults = <String>[];
        try {
          for (final language in const ['en', 'sv', 'fr']) {
            for (final phone in phones) {
              debugDefaultTargetPlatformOverride = TargetPlatform.linux;
              final where = '$language ${phone.$1.width.round()}';
              final errors = await collectFlutterErrors(() async {
                await largeTextScreens['1-choose-ride']!(
                  tester,
                  phone,
                  text,
                  language,
                );
                final book = _key('select-ride-book');
                final fault = controlFault(tester, book);
                if (fault != null) faults.add('$where button: $fault');
                for (final f in faultsIn(tester, book)) {
                  faults.add('$where button: $f');
                }
                // The pay row (session A, 14:35 and 15:58): the method's
                // name is whole; the line under it stays one line.
                final payName = _key('select-ride-pay-name');
                for (final f in faultsIn(tester, payName)) {
                  faults.add('$where pay name: $f');
                }
                // Session A (15:58): on 320 x 568 the chosen ride and its
                // price stay in view with the sheet low, as it opens.
                if (phone.$1.width == 320) {
                  for (final (what, finder) in [
                    ('chosen ride', find.text('Movera')),
                    ('its price', find.textContaining('259,00')),
                  ]) {
                    if (finder.evaluate().isEmpty) {
                      faults.add('$where $what: not there');
                      continue;
                    }
                    final fault = controlFault(tester, finder.first);
                    if (fault != null) faults.add('$where $what: $fault');
                    for (final f in faultsIn(tester, finder.first)) {
                      faults.add('$where $what: $f');
                    }
                  }
                }
                final prices = _prices.evaluate().length;
                if (prices == 0) faults.add('$where: no price');
                for (var i = 0; i < prices; i++) {
                  for (final f in faultsIn(tester, _prices.at(i))) {
                    // A price under the sheet's edge may be cut by the
                    // scrolling list; a price cut in its own box may not.
                    if (f.kind != 'clipped') faults.add('$where price: $f');
                  }
                }
              });
              for (final e in errors) {
                faults.add('$where: ${e.split('\n').first}');
              }
              await collectFlutterErrors(() => leaveScreen(tester));
              tester.takeException();
            }
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      },
    );
  }
}
