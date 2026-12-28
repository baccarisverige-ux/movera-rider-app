// W1-6: Schedule a ride. When neither the phone's position nor the typed
// address is found in time, the pickup page opens on a default point. That
// point is not the rider's pickup: Confirm waits until the pin was moved.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationRepository.debugForgetSessionFix();
    StartWarmup.debugReset();
  });
  tearDown(LocationRepository.debugForgetSessionFix);

  /// The test host has no location service and no address lookup, like a
  /// phone whose position and lookup do not answer in time.
  Future<void> openPin(WidgetTester tester, {String? pickup}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(home: ScheduleRide()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    if (pickup != null) {
      await tester.enterText(find.byType(TextField).at(0), pickup);
    }
    await tester.enterText(find.byType(TextField).at(1), 'Arlanda Airport');
    await tester.pump(const Duration(seconds: 1));
    final next = find.widgetWithText(ElevatedButton, 'Next');
    await tester.ensureVisible(next);
    tester.widget<ElevatedButton>(next).onPressed!();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ConfirmPickupSpot), findsOneWidget);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  VoidCallback? confirm(WidgetTester tester) => tester
      .widget<FilledButton>(
        find.descendant(
          of: find.byType(ConfirmPickupSpot),
          matching: find.widgetWithText(FilledButton, 'Confirm pickup spot'),
        ),
      )
      .onPressed;

  LatLng start(WidgetTester tester) => tester
      .widget<ConfirmPickupSpot>(find.byType(ConfirmPickupSpot))
      .initialPosition;

  for (final typed in [null, 'Klockarvagen 37']) {
    testWidgets('${typed ?? 'Current location'} not found: Confirm waits '
        'until the pin is moved', (tester) async {
      await openPin(tester, pickup: typed);
      expect(confirm(tester), isNull);
      expect(
        find.byKey(const ValueKey('pickup-fallback-hint')),
        findsOneWidget,
      );
      final map = tester.widget<CustomGoogleMap>(
        find.descendant(
          of: find.byType(ConfirmPickupSpot),
          matching: find.byType(CustomGoogleMap),
        ),
      );
      final from = start(tester);
      map.onCameraMove!(
        CameraPosition(
          target: LatLng(from.latitude + 0.01, from.longitude),
          zoom: 16,
        ),
      );
      map.onCameraIdle!();
      await tester.pump();
      expect(confirm(tester), isNotNull);
      await close(tester);
    });
  }

  testWidgets('it starts at the last place the app knows', (tester) async {
    await const LocationRepository().saveLastGoodFix(
      const GeoPoint(48.86, 2.33),
    );
    await openPin(tester);
    expect(start(tester), const LatLng(48.86, 2.33));
    expect(confirm(tester), isNull);
    await close(tester);
  });

  testWidgets('without a known place: the city of the last zone', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      LocationRepository.lastZoneKey: 'FR-PC',
    });
    await openPin(tester);
    expect(start(tester), const LatLng(48.8566, 2.3522));
    await close(tester);
  });

  testWidgets('nothing known: Stockholm, as before', (tester) async {
    await openPin(tester);
    expect(start(tester), const LatLng(59.3293, 18.0686));
    await close(tester);
  });
}
