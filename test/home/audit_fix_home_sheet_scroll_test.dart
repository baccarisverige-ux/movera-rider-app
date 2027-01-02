import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// UI-2: on short phones the expanded Home sheet used to cut off its bottom
/// content (Help centre) behind the bottom navigation, with no way to reach
/// it. The content now scrolls inside the sheet. Owner round 1: Help centre
/// left the sheet; its last content is now the "Start your journey" cards.
void main() {
  // New rider design (2027-01-02): the last cards of the page are the ride
  // types; they scroll clear above the glass bar, with the Recent flag off
  // and on, with and without recent places.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });

  for (final (viewport, scale) in const [
    (Size(320, 568), 1.0),
    (Size(375, 667), 1.0),
    (Size(390, 844), 2.0),
  ]) {
    testWidgets('the last card can be reached at $viewport text x$scale', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await pumpMoveraScreen(
          tester,
          const Home(),
          viewport: viewport,
          textScale: scale,
          useAppNavigatorKey: true,
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        Future<void> dragUp(Finder from) async {
          await tester.timedDrag(
            from,
            const Offset(0, -900),
            const Duration(milliseconds: 300),
            warnIfMissed: false,
          );
          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        // Open the sheet to the top stop, then scroll its content.
        // Home sheet v3e: one stop per drag, three to the top stop.
        for (var d = 0; d < 3; d++) {
          await dragUp(find.bySemanticsLabel('Toggle home panel').first);
        }
        await dragUp(find.byKey(const ValueKey('home-sheet-content-clip')));
        // At large text the page is long: scroll once more (from the middle
        // of the sheet).
        if (scale > 1) {
          await dragUp(find.byKey(const ValueKey('home-sheet-content-clip')));
        }

        final navTop = tester
            .getRect(find.byKey(const ValueKey('home-tab-bar-surface')))
            .top;
        expect(find.text('Help centre'), findsNothing);
        final last = tester.getRect(
          find.byKey(const ValueKey('home-ride-electric')),
        );
        expect(
          last.bottom,
          lessThanOrEqualTo(navTop),
          reason: 'the last card ($last) must scroll above the nav ($navTop)',
        );
        expect(last.top, greaterThanOrEqualTo(0));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final count in const [0, 3]) {
    for (final (viewport, scale) in const [
      (Size(320, 568), 1.0),
      (Size(375, 667), 1.0),
      (Size(390, 844), 2.0),
    ]) {
      testWidgets('Recent on, $count recent: the last item can be reached at '
          '$viewport text x$scale', (tester) async {
        HomeRecentPlaces.enabled = true;
        SharedPreferences.setMockInitialValues({
          if (count > 0)
            'movera_recent_addresses': const [
              'Arlanda Airport, 190 45 Stockholm-Arlanda',
              'Mall of Scandinavia, Stjärntorget 2, Solna',
              'Odenplan, Stockholm',
            ],
        });
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        try {
          await pumpMoveraScreen(
            tester,
            const Home(),
            viewport: viewport,
            textScale: scale,
            useAppNavigatorKey: true,
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          Future<void> dragUp(Finder from) async {
            await tester.timedDrag(
              from,
              const Offset(0, -900),
              const Duration(milliseconds: 300),
              warnIfMissed: false,
            );
            for (var i = 0; i < 15; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          for (var d = 0; d < 3; d++) {
            await dragUp(find.bySemanticsLabel('Toggle home panel').first);
          }
          // Then scroll the content from the middle of the sheet.
          await dragUp(find.byKey(const ValueKey('home-sheet-content-clip')));
          if (scale > 1) {
            await dragUp(find.byKey(const ValueKey('home-sheet-content-clip')));
          }

          final navTop = tester
              .getRect(find.byKey(const ValueKey('home-tab-bar-surface')))
              .top;
          final last = tester.getRect(
            find.byKey(const ValueKey('home-ride-electric')),
          );
          expect(
            last.bottom,
            lessThanOrEqualTo(navTop),
            reason: 'the last item ($last) must scroll above the nav ($navTop)',
          );
          expect(last.top, greaterThanOrEqualTo(0));
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }
}
