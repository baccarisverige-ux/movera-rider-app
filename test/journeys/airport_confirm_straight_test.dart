// Fable item 5 (frame log), 2026-12-15: destination = an airport. After
// Confirm on the airport screen it slid away and Plan your ride showed
// again, busy, before the categories. The airport screen now stays (its
// Confirm busy) until the categories cover it, then leaves unseen.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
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

  testWidgets('airport destination: Confirm goes straight to the '
      'categories; Plan your ride never shows in between', (tester) async {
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
    await tester.enterText(find.byType(TextField).at(1), 'Arlanda Airport');
    await tester.pump();
    final row = find.textContaining(
      'Stockholm Arlanda Airport',
      findRichText: true,
    );
    for (var i = 0; i < 60 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(row.first);
    final airport = find.byType(AirportTerminalPage, skipOffstage: false);
    for (var i = 0; i < 100 && airport.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(airport, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    final picker = find.byType(RoutePickerPage);
    final categories = find.byType(SelectRide, skipOffstage: false);
    var pickerShown = 0;
    for (var i = 0; i < 400 && categories.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (picker.evaluate().isNotEmpty) pickerShown++;
    }
    expect(categories, findsOneWidget);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (picker.evaluate().isNotEmpty) pickerShown++;
    }
    expect(pickerShown, 0, reason: 'frames with Plan your ride after Confirm');
    expect(
      tester.widget<SelectRide>(categories).destinationAddress,
      startsWith('ARN · '),
    );
    // Covered, the airport screen has left; Back shows Plan your ride.
    expect(airport, findsNothing);
    moveraNavigatorKey.currentState!.pop();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(airport, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  });
}
