import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Change ride: a booked ride read from the server (no zone kept on this
/// phone) is shown and saved on the clock of its pickup place.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    LocationRepository.debugForgetSessionFix();
    StartWarmup.debugReset();
    StockholmSchedule.clock = () => DateTime.utc(2027, 7, 8, 8);
  });
  tearDown(() {
    StockholmSchedule.clock = DateTime.now;
    RiderZones.useSamples();
    LocationRepository.debugForgetSessionFix();
  });

  // 10:00 in Tunis (UTC+1 all year), 11:00 in Stockholm.
  const at = '2027-07-10T09:00:00.000Z';
  Reservation read({double lat = 36.80, double lng = 10.18}) =>
      ApiReservationRepository.reservationOfTrip({
        'tripId': 'trp_1',
        'status': 'requested',
        'createdAt': '2027-07-08T08:00:00.000Z',
        'scheduledAt': at,
        'categoryId': 'economy',
        'pickup': {'address': 'Avenue Habib', 'lat': lat, 'lng': lng},
        'dropoff': {'address': 'La Marsa', 'lat': 36.88, 'lng': 10.32},
      });

  /// Through the pin page to the time page, nothing else touched.
  Future<ScheduleDateTimeSelector> toTime(
    WidgetTester tester,
    Reservation ride, {
    VoidCallback? opened,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(home: ScheduleRide(editing: ride)),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    opened?.call();
    // The test host looks no address up: a suggestion brings its point.
    await tester.enterText(find.byType(TextField).at(1), 'Friend');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    final pick = find.byKey(const ValueKey('address-suggestion-0'));
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.pump(const Duration(milliseconds: 200));
    final next = find.widgetWithText(ElevatedButton, 'Next');
    tester.widget<ElevatedButton>(next).onPressed!();
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final page = find.byType(ConfirmPickupSpot);
    final map = tester.widget<CustomGoogleMap>(
      find.descendant(of: page, matching: find.byType(CustomGoogleMap)),
    );
    map.onCameraMove!(
      const CameraPosition(target: LatLng(36.80, 10.18), zoom: 16),
    );
    map.onCameraIdle!();
    await tester.pump(const Duration(seconds: 2));
    tester
        .widget<FilledButton>(
          find.descendant(
            of: page,
            matching: find.widgetWithText(FilledButton, 'Confirm pickup spot'),
          ),
        )
        .onPressed!();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    return tester.widget(find.byType(ScheduleDateTimeSelector));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  test('read from the server: the clock of the pickup place', () {
    expect(read().timeZone, ZoneClock.tunis);
    expect(read().pickupWallTime, DateTime.utc(2027, 7, 10, 10));
    expect(read(lat: 59.33, lng: 18.06).timeZone, ZoneClock.stockholm);
  });

  test('no known zone holds the pickup: none is made up', () {
    RiderZones.useServer(const [RiderZones.sweden]);
    expect(read().timeZone, isNull);
  });

  testWidgets('a Tunis ride opens on 10:00, and saving it untouched does not '
      'move it', (tester) async {
    final page = await toTime(tester, read());
    expect(page.timeZone, ZoneClock.tunis);
    expect(page.session!.scheduledAt, DateTime.utc(2027, 7, 10, 10));
    expect(DateTime.parse(page.session!.scheduledAtWire!), DateTime.parse(at));
    await close(tester);
  });

  testWidgets('the zones were not known when it opened: the same', (
    tester,
  ) async {
    RiderZones.useServer(const [RiderZones.sweden]);
    final ride = read();
    final page = await toTime(tester, ride, opened: RiderZones.useSamples);
    expect(page.timeZone, ZoneClock.tunis);
    expect(DateTime.parse(page.session!.scheduledAtWire!), DateTime.parse(at));
    await close(tester);
  });
}
