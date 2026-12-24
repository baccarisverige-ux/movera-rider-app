import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';

/// 3B (ANSWERS 21:59, item 3): the Book later times across the turn of the
/// year, in Stockholm time, whatever clock the phone keeps.
void main() {
  final schedule = PickupSchedule.stockholm;

  test('23:50 on 31 December in Stockholm: the earliest pickup is 00:20 on '
      '1 January of the new year', () {
    // 2026-12-31 22:50 UTC = 23:50 CET.
    final now = DateTime.utc(2026, 12, 31, 22, 50);
    expect(schedule.minimumPickup(now), DateTime.utc(2027, 1, 1, 0, 20));
    expect(
      schedule.isLegalPickup(DateTime.utc(2027, 1, 1, 0, 20), now),
      isTrue,
    );
    expect(
      schedule.isLegalPickup(DateTime.utc(2027, 1, 1, 0, 15), now),
      isFalse,
    );
  });

  test('the horizon runs into the new year (30 days from 20 December)', () {
    final now = DateTime.utc(2026, 12, 20, 11);
    expect(schedule.latestPickup(30, now), DateTime.utc(2027, 1, 19, 12));
  });

  test(
    'a time chosen for 1 January is booked as that instant in Stockholm',
    () {
      final now = DateTime.utc(2026, 12, 31, 12);
      expect(
        schedule.toUtc(DateTime.utc(2027, 1, 1, 0, 30), now),
        DateTime.utc(2026, 12, 31, 23, 30),
      );
    },
  );
}
