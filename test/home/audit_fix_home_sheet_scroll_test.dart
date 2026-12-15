import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';

/// UI-2: on short phones the expanded Home sheet used to cut off its bottom
/// content (Help centre) behind the bottom navigation, with no way to reach
/// it. The content now scrolls inside the sheet. Owner round 1: Help centre
/// left the sheet; its last content is now the "Start your journey" cards.
void main() {
  // HOME-RECENT: the first loop pins today's Home (flag off, its last card
  // "Highly rated chauffeur"); the second runs the Home riders will see
  // (flag on): the last Recent row, or Plan ahead with no recent place,
  // scrolls above the nav and clears the fade.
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
        await dragUp(find.text('Rides per week').first);
        // At large text the page is long: scroll once more (from the middle
        // of the sheet).
        if (scale > 1) {
          await dragUp(find.byKey(const ValueKey('home-sheet-content-clip')));
        }

        final navTop = tester
            .getRect(find.byType(PremiumBottomNavItem).first)
            .top;
        expect(find.text('Help centre'), findsNothing);
        final last = tester.getRect(
          find
              .ancestor(
                of: find.text('Highly rated chauffeur'),
                matching: find.byType(InkWell),
              )
              .first,
        );
        expect(
          last.bottom,
          lessThanOrEqualTo(navTop),
          reason: 'the last card ($last) must scroll above the nav ($navTop)',
        );
        expect(last.top, greaterThanOrEqualTo(0));
        // Owner 2026-12-03: and fully clear of the content fade above the
        // floating pill.
        final clip = tester.renderObject<RenderClipRect>(
          find.byKey(const ValueKey('home-sheet-content-clip')),
        );
        final end = clip
            .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
            .dy;
        expect(
          last.bottom,
          lessThanOrEqualTo(end - HomeSheetScroll.fade * ResSize.h + 0.01),
          reason: 'the last card ($last) clears the fade (ends $end)',
        );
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

          // Short phones at normal text ("scroll only the addresses"): the
          // rows scroll inside their own area; scroll it to the last row.
          final list = find.byKey(const ValueKey('home-recent-list'));
          final inList = list.evaluate().isNotEmpty;
          if (inList) {
            await tester.timedDrag(
              list,
              const Offset(0, -300),
              const Duration(milliseconds: 300),
            );
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            final area = tester.getRect(list);
            final row = tester.getRect(
              find.byKey(ValueKey('home-recent-${count - 1}')),
            );
            expect(row.bottom, closeTo(area.bottom, 1), reason: 'row 3 shows');
            expect(row.top, greaterThanOrEqualTo(area.top - 0.5));
          }
          final navTop = tester
              .getRect(find.byType(PremiumBottomNavItem).first)
              .top;
          // The last item on the page: the list's area, the last row, or
          // Plan ahead with no recent place.
          final last = tester.getRect(
            inList
                ? list
                : count > 0
                ? find.byKey(ValueKey('home-recent-${count - 1}'))
                : find.byType(AdvanceBookingCard),
          );
          expect(find.byType(HomeJourneySection), findsNothing);
          expect(
            last.bottom,
            lessThanOrEqualTo(navTop),
            reason: 'the last item ($last) must scroll above the nav ($navTop)',
          );
          expect(last.top, greaterThanOrEqualTo(0));
          final clip = tester.renderObject<RenderClipRect>(
            find.byKey(const ValueKey('home-sheet-content-clip')),
          );
          final end = clip
              .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
              .dy;
          expect(
            last.bottom,
            lessThanOrEqualTo(
              // The page fits when only the list scrolls: no fade, the
              // content end itself.
              inList
                  ? end + 0.01
                  : end - HomeSheetScroll.fade * ResSize.h + 0.01,
            ),
            reason: 'the last item ($last) clears the fade (ends $end)',
          );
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
