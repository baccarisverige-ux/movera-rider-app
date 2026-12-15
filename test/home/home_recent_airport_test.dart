// Bug 1, phone (owner, 2026-12-15): a Recent at an enabled airport must open
// the airport screen; on Home it went straight to the categories (Home's
// Recent rows book through _useSavedPlaceAsDestination, no airport check).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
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
  tearDown(() => HomeRecentPlaces.enabled = recentWas);

  testWidgets('the Home Recent "Arlanda Airport (ARN)" opens the airport '
      'screen, then the categories with the terminal', (tester) async {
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
    await tester.pump();
    final page = find.byType(AirportTerminalPage);
    for (
      var i = 0;
      i < 200 &&
          page.evaluate().isEmpty &&
          find.byType(SelectRide).evaluate().isEmpty;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    debugPrint(
      'TEXTS: ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().join(' | ')}',
    );
    expect(find.byType(SelectRide), findsNothing);
    expect(page, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    final categories = find.byType(SelectRide);
    for (var i = 0; i < 60 && categories.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(categories, findsOneWidget);
    expect(
      tester.widget<SelectRide>(categories).destinationAddress,
      startsWith('ARN · '),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  });
}
