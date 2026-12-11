// Owner 2026-12-11: the Rides > Upcoming empty screen shows the owner's
// own picture, in the same place and size as before (full width, 140 pt
// tall, contained).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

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

  testWidgets('the owner picture, same place and size as before', (
    tester,
  ) async {
    await pumpEmpty(tester);
    expect(find.text('No upcoming rides'), findsOneWidget);
    final image = tester.widget<Image>(picture);
    expect(
      (image.image as AssetImage).assetName,
      'assets/images/rides_upcoming_empty.webp',
    );
    expect(image.fit, BoxFit.contain);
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
    final image = tester.widget<Image>(picture);
    await tester.runAsync(
      () => precacheImage(image.image, tester.element(picture)),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/rides_upcoming_empty_402x874.png'),
    );
    debugDisableShadows = true;
  });
}
