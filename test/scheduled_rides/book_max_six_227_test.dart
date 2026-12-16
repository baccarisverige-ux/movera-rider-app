import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/seed_rider_config_repository.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';

/// Contract v0.18.227 step B BOOK-MAX-6-DAYS (owner 2026-12-15 "max 6 days
/// ahead"; contract.json#configDefaults.reservations.maxAheadDays 6): the
/// app's fallbacks follow the contract (6 days), the server's number always
/// wins (a zone that stores 90 keeps 90), the picker never offers a moment
/// past the zone's window, and booking_too_far says the server's number.
Map<String, Object?> _doc(Map<String, Object?> booking) => {
  'version': 2,
  'publishedAt': '2026-12-16T00:00:00Z',
  'zoneId': 'Z001',
  'currency': 'SEK',
  'timeZone': 'Europe/Stockholm',
  'booking': booking,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('the fallback horizon is the contract default: 6 days', () {
    final contract =
        jsonDecode(File('contracts/contract.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(
      ((contract['configDefaults'] as Map)['reservations']
          as Map)['maxAheadDays'],
      6,
    );
    expect(RiderAppConfig.defaultBookingHorizonDays, 6);
    final seed = SeedRiderConfigRepository.seedFor('Z001');
    expect(seed.bookingHorizonDays, 6);
    expect(RiderAppConfig.fromJson(_doc({}))!.bookingHorizonDays, 6);
  });

  test("the server's number wins: an older zone that stores 90 keeps 90", () {
    expect(
      RiderAppConfig.fromJson(_doc({'maxAheadDays': 90}))!.bookingHorizonDays,
      90,
    );
    expect(
      RiderAppConfig.fromJson(_doc({'maxAheadDays': 6}))!.bookingHorizonDays,
      6,
    );
  });

  test('booking_too_far says the server\'s number, else 6', () {
    String text(int? limit) => reservationErrorMessage(
      BookLaterRefusedException('booking_too_far', limit: limit),
      ReservationAction.book,
    );
    expect(text(null), 'You can book at most 6 days ahead.');
    expect(text(6), 'You can book at most 6 days ahead.');
    expect(text(90), 'You can book at most 90 days ahead.');
  });

  test('the picker\'s last moment is today + 6 days, never later', () {
    final now = DateTime.utc(2026, 12, 16, 10, 3);
    const schedule = PickupSchedule(ZoneClock.stockholm);
    expect(schedule.horizonDays, 6);
    final last = schedule.latestPickup(6, now);
    final lastUtc = ZoneClock.toUtc(last, ZoneClock.stockholm);
    expect(lastUtc.isAfter(now.add(const Duration(days: 6))), isFalse);
    expect(
      now.add(const Duration(days: 6)).difference(lastUtc).inMinutes,
      lessThan(StockholmSchedule.slotMinutes),
    );
    expect(schedule.isLegalPickup(last, now), isTrue);
    // The upper bound is the selector's (its horizon clamp, next test);
    // isLegalPickup checks only the earliest pickup.
  });

  testWidgets('the selector with the default horizon brings day 7 back to 6', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 16, 10);
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await ScheduleDateTimeSelector.choose(
                context,
                initial: DateTime(2026, 12, 23, 9),
                now: () => now,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
      find.text('Rides can be booked up to 6 days ahead. Pickup time updated.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('schedule-continue')));
    await tester.pumpAndSettle();
    final booked = ZoneClock.toUtc(picked!, ZoneClock.stockholm);
    expect(booked.isAfter(now.add(const Duration(days: 6))), isFalse);
  });
}
