// OWNER FINAL AIRPORT FLOW (2026-12-15), the app's real path (Home, the
// in-process server):
// 1. Destination airport: tapping it on the search screen opens the airport
//    screen; the terminal is the drop-off; then the categories.
// 2. Pickup airport: NO airport screen on the search screen; the categories
//    as normal; then Set pickup offers the terminal (no 300 m circle).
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
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitFor(WidgetTester tester, Finder f, {int tries = 60}) async {
  for (var i = 0; i < tries && f.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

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

  Future<void> openSearch(WidgetTester tester) async {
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
    await _waitFor(tester, find.text('Where to?'), tries: 20);
    await tester.tap(find.text('Where to?'));
    for (
      var i = 0;
      i < 40 && find.byType(TextField).evaluate().length < 2;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 450));
  }

  Future<void> pick(
    WidgetTester tester,
    int field,
    String typed,
    String row,
  ) async {
    await tester.enterText(find.byType(TextField).at(field), typed);
    await tester.pump();
    // A search row (not the field's own text).
    final found = find.descendant(
      of: find.byKey(const ValueKey('route-picker-row-0')),
      matching: find.textContaining(row, findRichText: true),
    );
    await _waitFor(tester, found);
    await tester.tap(found.first);
    await tester.pump();
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  }

  testWidgets('destination Arlanda: the airport screen, then the categories '
      'with the terminal as the drop-off', (tester) async {
    await openSearch(tester);
    await pick(tester, 0, 'Stockholm Central', 'Stockholm Central');
    await pick(tester, 1, 'Arlanda', 'Stockholm Arlanda Airport');
    await _waitFor(tester, find.byType(AirportTerminalPage));
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    expect(find.byType(SelectRide), findsNothing);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await _waitFor(tester, find.byType(SelectRide));
    expect(
      tester.widget<SelectRide>(find.byType(SelectRide)).destinationAddress,
      startsWith('ARN · '),
    );
    await end(tester);
  });

  testWidgets('pickup Arlanda: no airport screen on search; the categories; '
      'then Set pickup offers the terminal', (tester) async {
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    await openSearch(tester);
    await pick(tester, 0, 'Arlanda', 'Stockholm Arlanda Airport');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AirportTerminalPage), findsNothing);
    await pick(tester, 1, 'Stockholm Central', 'Stockholm Central');
    final categories = find.byType(SelectRide);
    await _waitFor(tester, categories, tries: 300);
    expect(find.byType(AirportTerminalPage), findsNothing);
    expect(categories, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
    final select = find.text('Select Movera');
    await _waitFor(tester, select);
    await tester.ensureVisible(select);
    await tester.tap(select);
    await _waitFor(tester, find.byType(SetPickupPage));
    expect(find.byType(SetPickupPage), findsOneWidget);
    await _waitFor(tester, find.byType(AirportTerminalPage));
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await _waitFor(tester, find.textContaining('ARN · '));
    expect(find.textContaining('ARN · '), findsWidgets);
    await end(tester);
  });
}
