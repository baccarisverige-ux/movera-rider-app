// Bug 1, phone (owner, 2026-12-15): a place at an enabled airport tapped on
// Home must open the airport screen; it went straight to the categories
// (Home's places book through _useSavedPlaceAsDestination, which had no
// airport check). This branch has no Home Recent section: the saved Home
// place at Arlanda takes the same path.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _place = 'Stockholm Arlanda Airport';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    AirportPlaceMemory.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_home_address': _place,
    });
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  testWidgets('the saved Home place "Arlanda Airport (ARN)" opens the '
      'airport screen, then the categories with the terminal', (tester) async {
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
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey('home-places')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(
      find.byKey(const ValueKey('places-popup-place-home-Home')),
    );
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
