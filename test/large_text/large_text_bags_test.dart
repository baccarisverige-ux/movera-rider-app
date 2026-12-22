import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

/// Job C7 (b), 2026-12-22: on Confirm pickup, with the sheet up, the bags
/// choices ("No", "1–2", "3+") are whole and nothing overflows, at text
/// 1.0, 1.6, 2.0 and 3.12, on 320x568, 375x667 and 390x844, in English,
/// Swedish and French. Before, the 26 pt choices in a 32 pt track cut their
/// text from 2.0 and the row overflowed in French.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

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

  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('2-confirm-pickup: bags choices whole at text $text', (
      t,
    ) async {
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await largeTextScreens['2-confirm-pickup']!(
                t,
                phone,
                text,
                language,
              );
              // The sheet up (a tap on its handle), where the bags show.
              await t.tap(_key('set-pickup-handle'), warnIfMissed: false);
              for (var frame = 0; frame < 40; frame++) {
                await t.pump(const Duration(milliseconds: 16));
              }
              for (var i = 0; i < 3; i++) {
                final choice = _key('set-pickup-bags-$i');
                final seen = await swipeUntil(
                  t,
                  () =>
                      choice.evaluate().isNotEmpty &&
                      faultsIn(t, choice).isEmpty &&
                      controlFault(t, choice) == null,
                );
                if (!seen) {
                  final why = choice.evaluate().isEmpty
                      ? 'not there'
                      : [
                          controlFault(t, choice),
                          ...faultsIn(t, choice),
                        ].whereType<Object>().join(', ');
                  faults.add('$where bags $i: $why');
                }
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
            await collectFlutterErrors(() => leaveScreen(t));
            t.takeException();
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
