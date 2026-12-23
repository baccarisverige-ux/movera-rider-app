import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';

/// Job C7, session A 18:08 (seen on the live page at 360 wide): the bottom
/// tabs at 2.0 said "Pay…", "Activ…", "Acco…". The names are whole from
/// text 1.6 (they may grow less, never below 1.0); the bar keeps its
/// height. Up to 1.5 nothing changes.
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('tab names whole at text $text', (tester) async {
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final size in const [
            Size(320, 568),
            Size(360, 800),
            Size(390, 844),
          ]) {
            debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
            L10n.use(language);
            final where = '$language ${size.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await pumpMoveraScreen(
                tester,
                // The app's theme, so the tabs are drawn in its font.
                Theme(data: moveraTheme(), child: const Home()),
                viewport: size,
                textScale: text,
                useAppNavigatorKey: true,
                locale: Locale(language),
              );
              for (var i = 0; i < 10; i++) {
                await tester.pump(const Duration(milliseconds: 100));
              }
              final items = find.byType(PremiumBottomNavItem);
              if (items.evaluate().length != 4) {
                faults.add('$where: ${items.evaluate().length} tabs');
              }
              for (var i = 0; i < items.evaluate().length; i++) {
                final item = tester.widget<PremiumBottomNavItem>(items.at(i));
                final paragraph = tester.renderObject<RenderParagraph>(
                  find.descendant(
                    of: items.at(i),
                    matching: find.text(item.label),
                  ),
                );
                if (paragraph.didExceedMaxLines) {
                  faults.add('$where: "${item.label}" ends in "…"');
                }
                final grown = paragraph.textScaler.scale(1);
                if (grown < 1) {
                  faults.add('$where: "${item.label}" under 1.0 ($grown)');
                }
                if (text < 1.6 && grown != text) {
                  faults.add('$where: "${item.label}" changed below 1.6');
                }
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
        L10n.use('en');
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
