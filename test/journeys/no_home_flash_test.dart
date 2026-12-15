// Owner (TestFlight 128): "sometimes the next screen comes with one WRONG
// screen appearing first". Matrix run on the TEST server: after the rider
// chose the destination, Plan your ride closed and HOME showed for a moment
// (while the route was tidied with two geocodes) before the categories
// opened. Plan your ride now stays until the categories cover it.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AirportPlaceMemory.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  testWidgets('from the destination tap to the categories and Back again, '
      'Home never shows; Plan your ride stays under the categories', (
    tester,
  ) async {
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
    await tester.tap(find.text('Where to?'));
    for (
      var i = 0;
      i < 40 && find.byType(TextField).evaluate().length < 2;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 450));
    await tester.enterText(find.byType(TextField).at(0), 'Stockholm Central');
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), 'Odenplan');
    await tester.pump();
    final row = find.descendant(
      of: find.byKey(const ValueKey('route-picker-row-0')),
      matching: find.textContaining('Odenplan', findRichText: true),
    );
    for (var i = 0; i < 60 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(row.first);
    final picker = find.byType(RoutePickerPage, skipOffstage: false);
    final categories = find.byType(SelectRide, skipOffstage: false);
    var homeAlone = 0;
    for (var i = 0; i < 400 && categories.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (categories.evaluate().isNotEmpty) break;
      // Home shows when Plan your ride is gone, or sliding away (its
      // route reversing) with nothing on top yet.
      final shown = picker.evaluate();
      final leaving =
          shown.isNotEmpty &&
          ModalRoute.of(shown.first)?.animation?.status ==
              AnimationStatus.reverse;
      if (shown.isEmpty || leaving) homeAlone++;
    }
    expect(categories, findsOneWidget);
    expect(homeAlone, 0, reason: 'frames with Home alone on screen');
    // The categories open over Plan your ride, which stays under them.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(categories, findsOneWidget);
    expect(picker, findsOneWidget);

    // The real categories move the ride through its quote states while
    // they load (TEST server run): that is no booking, Plan your ride stays.
    final before = AppScope.instance.ride.status;
    AppScope.instance.ride.status = RideStatus.quoteLoading;
    await tester.pump();
    AppScope.instance.ride.status = RideStatus.rideOptionsReady;
    await tester.pump();
    AppScope.instance.ride.status = before;
    await tester.pump();
    expect(picker, findsOneWidget, reason: 'still under the categories');

    // Back: the categories leave onto Plan your ride, never onto Home.
    moveraNavigatorKey.currentState!.pop();
    var homeOnBack = 0;
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (picker.evaluate().isEmpty) homeOnBack++;
    }
    expect(homeOnBack, 0, reason: 'frames with Home on screen after Back');
    expect(categories, findsNothing);
    // One Plan your ride, usable, with the same route.
    expect(picker, findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const ValueKey('route-picker-field-destination')),
          )
          .controller!
          .text,
      contains('Odenplan'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  });
}
