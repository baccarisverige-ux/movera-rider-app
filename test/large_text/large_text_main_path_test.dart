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

/// Large text (job 2026-12-22): a price, a safety button and the main button
/// must be whole at every text size, on 320x568, 375x667 and 390x844, in
/// English, Swedish and French.
///
/// PROOF, NOT A GATE: at text 2.0 and 3.12 most of these are RED on
/// 9802c0a1. No repair is made here; the list goes to the owner's session
/// first. Pictures: docs/pictures/large-text/.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

/// Screen → what must be whole on it the moment it opens.
const _whole = {
  '1-choose-ride': ['select-ride-book'],
  '2-confirm-pickup': ['set-pickup-confirm'],
  '4-searching': ['trip-safety-button'],
  '5-on-the-way': ['trip-safety-button'],
  '6-in-trip': ['trip-safety-button'],
  '7-completed': ['ride-completed-done'],
};

/// Screen → what may need a swipe, but must then be whole.
const _afterSwipe = {
  '7-completed': ['completion-hero-amount'],
  '9-safety-kit': ['safety-sos', 'safety-share-trip'],
};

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

  for (final screen in {..._whole.keys, ..._afterSwipe.keys}) {
    for (final text in textScales) {
      testWidgets('$screen: whole at text $text', (tester) async {
        final faults = <String>[];
        try {
          for (final language in const ['en', 'sv', 'fr']) {
            for (final phone in phones) {
              debugDefaultTargetPlatformOverride = TargetPlatform.linux;
              final where = '$language ${phone.$1.width.round()}';
              final errors = await collectFlutterErrors(() async {
                await largeTextScreens[screen]!(tester, phone, text, language);
                for (final key in _whole[screen] ?? const <String>[]) {
                  final fault = controlFault(tester, _key(key));
                  if (fault != null) faults.add('$where $key: $fault');
                  for (final f in faultsIn(tester, _key(key))) {
                    faults.add('$where $key: $f');
                  }
                }
                for (final key in _afterSwipe[screen] ?? const <String>[]) {
                  final seen = await swipeUntil(
                    tester,
                    () => controlFault(tester, _key(key)) == null,
                  );
                  if (!seen) faults.add('$where $key: never whole');
                  for (final f in faultsIn(tester, _key(key))) {
                    if (f.kind != 'clipped') faults.add('$where $key: $f');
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
      });
    }
  }
}
