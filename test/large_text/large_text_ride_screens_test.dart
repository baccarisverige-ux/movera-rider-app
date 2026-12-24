// L-RIDER-LARGE-TEXT-20 (row 999): the ride screens and Set pickup at text
// size 1.6 (just above the 1.5 switch), 2.0 and 3.12 on the smallest phones. Nothing may run over its edge:
// no "overflowed" from Flutter on any screen, in any language.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';

import '../fixtures/fake_maps_platform.dart';
import 'large_text_screens.dart';

typedef _Screen =
    Future<void> Function(WidgetTester t, Phone p, double text, String l);

/// A booked ride with its driver: name, rating, car and plate.
Future<ReservationController> _booked() async {
  final c = ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(),
      nextId: () => 'rsv_large',
    ),
  );
  await c.create(
    ReservationDraft(
      scheduledPickupAt: DateTime.utc(2026, 12, 27, 7, 30),
      pickup: const ReservationPlace(label: 'Sergels torg 1, 111 57 Stockholm'),
      destination: const ReservationPlace(label: 'Arlanda Terminal 5'),
      categoryId: 'economy',
      categoryName: 'Movera',
      categoryImage: 'assets/images/rides/movera.webp',
      price: 522,
      paymentMethod: 'Cash',
    ),
  );
  await c.assignMockDriver(
    'rsv_large',
    driver: const ReservationDriver(
      firstName: 'Amina',
      rating: 4.9,
      vehicle: 'Volvo EX40',
      plate: 'ABC 123',
    ),
  );
  return c;
}

final Map<String, _Screen> _screens = {
  'booked-ride-with-driver': (t, p, text, l) async {
    await pumpLargeTextScreen(
      t,
      UpcomingReservationPage(
        reservationId: 'rsv_large',
        controller: await _booked(),
      ),
      p,
      text,
      l,
    );
    // The driver row (name, rating, car, plate), further down at large
    // text.
    await t.scrollUntilVisible(
      find.text('Amina'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
  },
  for (final (stops, keyboard) in const [
    (<String>[], false),
    (['Odenplan 2, 113 22 Stockholm'], false),
    (['Odenplan 2, 113 22 Stockholm'], true),
  ])
    'plan-your-ride${stops.isEmpty ? '' : '-with-stop'}'
        '${keyboard ? '-keyboard' : ''}': (t, p, text, l) async {
      await pumpLargeTextScreen(
        t,
        RoutePickerPage(
          pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
          destinationAddress: 'Hornsgatan 2, 118 20 Stockholm',
          stops: stops,
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: 'Sveavägen 1, 111 57 Stockholm',
          workAddress: null,
          recent: const ['Kungsgatan 42, 111 56 Stockholm'],
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (s) async => null,
        ),
        p,
        text,
        l,
      );
      // The keyboard up, as when the rider types.
      if (keyboard) t.view.viewInsets = const FakeViewPadding(bottom: 300);
    },
  'choose-ride-when-sheet': (t, p, text, l) async {
    await largeTextScreens['1-choose-ride']!(t, p, text, l);
    final square = find.byKey(const ValueKey('select-ride-book-later'));
    await t.ensureVisible(square);
    await t.pump();
    await t.tap(square, warnIfMissed: false);
  },
  for (final sheet in const ['', '-date-sheet', '-time-sheet'])
    'book-later-time$sheet': (t, p, text, l) async {
      await pumpLargeTextScreen(
        t,
        ScheduleDateTimeSelector(
          body: const SizedBox.shrink(),
          now: () => DateTime(2026, 12, 24, 10, 5),
          onConfirm: () {},
        ),
        p,
        text,
        l,
      );
      if (sheet.isEmpty) return;
      final tile = sheet == '-date-sheet'
          ? find.byType(LaterCalendarIcon).first
          : find.byIcon(Icons.schedule_rounded);
      await t.ensureVisible(tile);
      await t.pump();
      await t.tap(tile, warnIfMissed: false);
    },
  'set-pickup-spot': (t, p, text, l) => pumpLargeTextScreen(
    t,
    const ConfirmPickupSpot(
      initialPosition: LatLng(59.3293, 18.0686),
      initialAddress: 'Sergels torg 1, 111 57 Stockholm',
    ),
    p,
    text,
    l,
  ),
};

/// Every "overflowed" Flutter reports while [body] runs.
Future<List<String>> _overflows(
  WidgetTester t,
  Future<void> Function() body,
) async {
  final seen = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    if (s.contains('overflowed')) {
      seen.add(d.exceptionAsString().split('\n').first);
    } else {
      old?.call(d);
    }
  };
  try {
    await body();
    await largeTextFrames(t);
  } finally {
    FlutterError.onError = old;
    // The Choose a ride harness sets it.
    debugDefaultTargetPlatformOverride = null;
  }
  return seen;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = true);
  for (final entry in _screens.entries) {
    for (final phone in phones.take(2)) {
      for (final text in const [1.6, 2.0, 3.12]) {
        for (final l in const ['en', 'sv', 'fr']) {
          testWidgets(
            '${entry.key} ${phone.$1.width.round()} text $text $l: nothing runs over',
            (t) async {
              final seen = await _overflows(
                t,
                () => entry.value(t, phone, text, l),
              );
              expect(seen, isEmpty);
            },
          );
        }
      }
    }
  }
}
