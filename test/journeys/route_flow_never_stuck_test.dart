// Fable (B), 2026-12-15: after the rider picks the destination, Plan your
// ride stays on screen, busy, until the categories cover it. If anything
// in between failed, it stayed there busy for good. It now always closes
// and the error is reported.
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

  tearDown(() => debugRouteFlowFault = null);

  testWidgets('a failure after the pick never leaves the busy Plan your '
      'ride on screen', (tester) async {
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
    debugRouteFlowFault = () async => throw StateError('route flow fault');
    await tester.tap(row.first);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isA<StateError>());
    expect(find.byType(RoutePickerPage, skipOffstage: false), findsNothing);
    expect(find.text('Where to?'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
