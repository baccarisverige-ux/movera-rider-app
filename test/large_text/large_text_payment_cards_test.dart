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

/// Large text, job C3 (2026-12-22): on the Payment page every saved card
/// keeps its last four digits ("Mastercard •••• 4444", never "•••• 4…"):
/// after a swipe if needed, the card's name is whole, at text 1.0, 2.0 and
/// 3.12, on 320x568, 375x667 and 390x844, in English, Swedish and French.
/// The cards are the stand-ins of test/payments/payment_screen_fakes.dart.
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
    testWidgets('3-payment: each card keeps its last four digits at text '
        '$text', (tester) async {
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await largeTextScreens['3-payment']!(
                tester,
                phone,
                text,
                language,
              );
              for (final last4 in const ['4242', '4444']) {
                final card = find.textContaining('•••• $last4');
                final seen = await swipeUntil(
                  tester,
                  () =>
                      card.evaluate().isNotEmpty &&
                      faultsIn(tester, card.first).isEmpty &&
                      controlFault(tester, card.first) == null,
                );
                if (!seen) {
                  faults.add(
                    '$where $last4: '
                    '${card.evaluate().isEmpty ? 'not there' : faultsIn(tester, card.first).join(', ')}',
                  );
                }
              }
            });
            for (final e in errors) {
              // Known, outside job C3 (REPORT-C, question): "Paying as"
              // overflows 2.2 pt in French on 320 at 3.12. Only that one.
              if (e.contains('paying_as_card.dart:43:')) continue;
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
