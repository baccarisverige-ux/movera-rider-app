import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// RIDER-CHOOSE-RIDE-V38 step 0 (move-only, RULE 25): Choose your ride at
/// LOW, MIDDLE and FULL on three phones. The goldens were made on main
/// 5ad02faa before select_ride.dart was split; the split must match them
/// with pixel diff 0.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const phones = <(String, Size, double, double)>[
    ('402x874', Size(402, 874), 62, 34),
    ('390x844', Size(390, 844), 47, 34),
    ('320x568', Size(320, 568), 0, 0),
  ];
  const stops = ['low', 'middle', 'full'];
  final shot = GlobalKey();

  for (final (name, size, top, bottom) in phones) {
    for (final stop in stops) {
      testWidgets(
        'step 0 golden @ $name, $stop',
        // Proof of step 0 only (move-only commit dfe2bf25: pixel diff 0
        // against main 5ad02faa). Steps 1-4 change the screen on purpose.
        skip: true,
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
          tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
          addTearDown(tester.view.reset);
          try {
            await tester.pumpWidget(
              RepaintBoundary(
                key: shot,
                child: MoveraScreenUtilInit(
                  builder: (_, __) => const MaterialApp(
                    home: SelectRide(
                      pickupAddress: 'Drottninggatan 1',
                      destinationAddress: 'Arlanda Terminal 5',
                      pickupPosition: LatLng(59.3293, 18.0686),
                      destinationPosition: LatLng(59.6498, 17.9238),
                    ),
                  ),
                ),
              ),
            );
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            final sheet = tester.widget<DraggableScrollableSheet>(
              find.byKey(const ValueKey('select-ride-sheet')),
            );
            final target = switch (stop) {
              'low' => sheet.minChildSize,
              'middle' => sheet.snapSizes!.first,
              _ => sheet.maxChildSize,
            };
            sheet.controller!.jumpTo(target);
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(tester.takeException(), isNull);
            await expectLater(
              find.byKey(shot),
              matchesGoldenFile('goldens/choose_ride_step0_${name}_$stop.png'),
            );
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump(const Duration(seconds: 2));
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }
}
