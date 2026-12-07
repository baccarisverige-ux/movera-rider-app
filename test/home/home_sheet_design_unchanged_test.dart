import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home sheet, 2 stops: "design unchanged" as a test. At the middle stop
/// and at full, the main parts sit exactly where main (992df805) drew them
/// at its middle stop (old stop 2) and its full stop (old stop 4). Rects
/// measured on main with the same set-up (no view insets).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final main = <Size, Map<String, Map<String, Rect>>>{
    const Size(390, 844): {
      'middle': {
        'where': Rect.fromLTRB(23.7, 595.1, 273.0, 653.8),
        'chips': Rect.fromLTRB(50.0, 691.4, 120.6, 703.4),
        'plan': Rect.fromLTRB(18.7, 733.1, 371.3, 996.1),
        'journey': Rect.fromLTRB(18.7, 1005.4, 371.3, 1229.4),
        'bar': Rect.fromLTRB(57.4, 757.6, 332.6, 811.8),
      },
      'full': {
        'where': Rect.fromLTRB(23.7, 116.7, 273.0, 175.4),
        'chips': Rect.fromLTRB(50.0, 213.0, 120.6, 225.0),
        'plan': Rect.fromLTRB(18.7, 242.7, 371.3, 505.7),
        'journey': Rect.fromLTRB(18.7, 515.0, 371.3, 738.9),
        'bar': Rect.fromLTRB(57.4, 757.6, 332.6, 811.8),
      },
    },
    const Size(320, 568): {
      'middle': {
        'where': Rect.fromLTRB(19.6, 370.5, 223.4, 418.2),
        'chips': Rect.fromLTRB(41.2, 449.0, 99.0, 459.0),
        'plan': Rect.fromLTRB(15.4, 485.4, 304.6, 696.0),
        'journey': Rect.fromLTRB(15.4, 703.6, 304.6, 881.6),
        'bar': Rect.fromLTRB(47.1, 497.4, 272.9, 541.6),
      },
      'full': {
        'where': Rect.fromLTRB(19.6, 107.2, 223.4, 154.9),
        'chips': Rect.fromLTRB(41.2, 185.8, 99.0, 195.8),
        'plan': Rect.fromLTRB(15.4, 210.1, 304.6, 420.7),
        'journey': Rect.fromLTRB(15.4, 428.4, 304.6, 606.4),
        'bar': Rect.fromLTRB(47.1, 497.4, 272.9, 541.6),
      },
    },
  };

  final parts = <String, Finder>{
    'where': find.byKey(const ValueKey('home-where-to')),
    'chips': find.text('Set Home'),
    'plan': find.byType(AdvanceBookingCard),
    'journey': find.byType(HomeJourneySection),
    'bar': find.byKey(const ValueKey('home-tab-bar-surface')),
  };

  for (final MapEntry(key: size, value: stops) in main.entries) {
    testWidgets('design unchanged: Where to?, chips, Plan ahead, journey '
        'cards and tab bar at middle and full match main @ '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      void check(String stop) {
        for (final MapEntry(key: name, value: want) in stops[stop]!.entries) {
          final got = tester.getRect(parts[name]!.first);
          for (final (a, b, side) in [
            (got.left, want.left, 'left'),
            (got.top, want.top, 'top'),
            (got.right, want.right, 'right'),
            (got.bottom, want.bottom, 'bottom'),
          ]) {
            expect(a, closeTo(b, 0.1), reason: '$stop $name $side: $got');
          }
        }
      }

      await frames(10);
      check('middle');
      final r = tester.getRect(
        find.byKey(const ValueKey('home-sheet-surface')),
      );
      await tester.flingFrom(
        Offset(r.left + 30, r.top + 40),
        const Offset(0, -80),
        2000,
      );
      await frames(15);
      check('full');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
