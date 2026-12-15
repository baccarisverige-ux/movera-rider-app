// Fable item 10 (frame log at 600 ms latency), 2026-12-15: a Home Recent
// or saved place at an airport ran three server reads (the airports, the
// airport's points, the pickup) with nothing on screen: Home sat still,
// then the airport screen appeared. A small loader now shows over Home
// meanwhile, and is gone before the airport screen opens.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _recent = 'Arlanda Airport (ARN), Stockholm-Arlanda, Sverige';

void main() {
  final recentWas = HomeRecentPlaces.enabled;
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    HomeRecentPlaces.enabled = true;
    AirportPlaceMemory.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_recent_addresses': [_recent],
      // Where the server's geocode put the owner's earlier pick.
      recentPointsKey: encodeRecentPoints({
        _recent: const GeoPoint(59.6498, 17.9238),
      }),
    });
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    HomeRecentPlaces.enabled = recentWas;
    AirportRepository.debugBeforeRead = null;
  });

  testWidgets('a Recent at an airport: a loader shows while it is read, '
      'gone when the airport screen opens', (tester) async {
    // The server is slow: the airport reads wait until the test lets them.
    final server = Completer<void>();
    var asked = 0;
    AirportRepository.debugBeforeRead = () {
      asked++;
      return server.future;
    };
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    final row = find.byKey(const ValueKey('home-recent-0'));
    for (var i = 0; i < 40 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(row, findsOneWidget);
    // The row's own handler (at this size the row sits under the tab bar).
    tester.widget<InkWell>(row).onTap!();
    final loader = find.byKey(const ValueKey('home-place-loader'));
    final page = find.byType(AirportTerminalPage);
    var shown = 0;
    var together = 0;
    // Until the flow asks the server for the airport (the pickup first).
    for (var i = 0; i < 1500 && asked == 0; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (loader.evaluate().isNotEmpty) shown++;
    }
    expect(asked, greaterThan(0));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (loader.evaluate().isNotEmpty) shown++;
    }
    expect(page, findsNothing);
    server.complete();
    for (var i = 0; i < 200 && page.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(page, findsOneWidget);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (loader.evaluate().isNotEmpty) together++;
    }
    expect(shown, greaterThan(30), reason: 'frames with the loader');
    expect(together, 0, reason: 'the loader stays over the airport screen');
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(loader, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  });
}
