// RIDES-EXPAND (owner mockup 2026-12-10): Activity > Rides with cards that
// open in place, at 402 x 874 with the real fonts. Completed (first card
// open, second closed), Completed with the second open too, Cancelled, and
// Get help with the ride's details already written. Written to
// real_font/rides_expand/ with --update-goldens and compared otherwise.
// The map is a test sketch of what the app hands Google Maps (the route
// line, casing and the pickup / drop-off pins), not Google's tiles.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/route_sketch_maps_platform.dart';
import '../history/rides_expand_harness.dart';
import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/real_fonts.dart';
import 'real_font_assets.dart';
import '../support/picture_clock.dart';

void main() {
  pictureClock();
  late GoogleMapsFlutterPlatform previousPlatform;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    serveTestFontAssets();
    SharedPreferences.setMockInitialValues({});
    previousPlatform = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = RouteSketchMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
  });
  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previousPlatform;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
  });

  const shot = ValueKey('rides-expand-shot');
  const dir = 'real_font/rides_expand';

  Future<void> snap(WidgetTester t, String name) async {
    await precacheShownImages(t);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('$dir/rides_402x874_$name.png'),
    );
  }

  testWidgets('real-font 402x874 Completed: first open, second closed', (
    t,
  ) async {
    debugDisableShadows = false;
    await pumpExpandRides(t, tab: 1, boundary: shot);
    await snap(t, 'completed_first_open');
    debugDisableShadows = true;
  });

  testWidgets('real-font 402x874 Completed: the second opened too', (t) async {
    debugDisableShadows = false;
    await pumpExpandRides(t, tab: 1, boundary: shot);
    final chevron = find.byKey(
      const ValueKey('ride-card-chevron-ondemand-trip_solna'),
    );
    await t.ensureVisible(chevron);
    await t.pumpAndSettle();
    await t.tap(chevron);
    await t.pumpAndSettle();
    // Bring the second card's top (its map) to the top of the list.
    final list = find.byType(Scrollable).last;
    final second = find.byKey(const ValueKey('history-ride-trip_solna'));
    final dy = t.getTopLeft(second).dy - t.getTopLeft(list).dy - 12;
    await t.drag(list, Offset(0, -dy));
    await t.pumpAndSettle();
    await snap(t, 'completed_second_open');
    debugDisableShadows = true;
  });

  testWidgets('real-font 402x874 Cancelled: first open', (t) async {
    debugDisableShadows = false;
    await pumpExpandRides(t, tab: 2, boundary: shot);
    await snap(t, 'cancelled_first_open');
    debugDisableShadows = true;
  });

  testWidgets('real-font 402x874 Get help, chosen and written', (t) async {
    debugDisableShadows = false;
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RideHelpScreen(
            ride: completedRides.first,
            topics: () async => const [
              'ride_dispute',
              'help',
              'lost_item',
              'payment',
              'other',
            ],
            send:
                ({
                  String? tripId,
                  required String category,
                  required String subject,
                  required String text,
                }) async {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Price or payment'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('ride-help-message')),
      'The price is wrong',
    );
    await t.pumpAndSettle();
    await snap(t, 'get_help_prefilled');
    debugDisableShadows = true;
  });
}
