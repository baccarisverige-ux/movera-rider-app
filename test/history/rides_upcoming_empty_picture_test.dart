// The Rides > Upcoming empty screen shows the approved drawing (calendar and
// blue car, owner 2026-12-24), in the same place and size as the picture
// before it (full width, 140 pt tall, contained).
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import '../rider_look/plain_drawings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final shot = GlobalKey();
  final picture = find.byKey(const ValueKey('rides-upcoming-empty-picture'));

  Future<void> pumpEmpty(WidgetTester tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RideHistory(
            reservations: ReservationController(
              store: LocalReservationRepository(
                storage: MemoryReservationStorage(),
                nextId: () => 'rsv_empty',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the approved drawing, same place and size as before', (
    tester,
  ) async {
    await pumpEmpty(tester);
    expect(find.text('No upcoming rides'), findsOneWidget);
    final drawing = find.descendant(
      of: picture,
      matching: find.byType(SvgPicture),
    );
    expect(
      [
        for (final d in tester.widgetList<SvgPicture>(drawing))
          (d.bytesLoader as SvgAssetLoader).assetName,
      ],
      [RiderPlainDrawing.calendar.asset, RiderPlainDrawing.car.asset],
    );
    // Contained: no part of the drawing leaves its place.
    for (var i = 0; i < 2; i++) {
      final part = tester.getRect(drawing.at(i));
      expect(
        tester.getRect(picture).expandToInclude(part),
        tester.getRect(picture),
      );
    }
    final box = tester.getSize(picture);
    expect(box.height, 140);
    expect(box.width, 402 - 2 * 24);
    // The old picture stays in the app (Book for later still shows it).
    expect(
      find.image(
        const AssetImage('assets/images/schedule_timeline_exact_v3.png'),
      ),
      findsNothing,
    );
  });

  testWidgets('golden: Rides > Upcoming, empty', (tester) async {
    debugDisableShadows = false;
    await pumpEmpty(tester);
    await precachePlainDrawings(tester);
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/rides_upcoming_empty_402x874.png'),
    );
    debugDisableShadows = true;
  });
}
