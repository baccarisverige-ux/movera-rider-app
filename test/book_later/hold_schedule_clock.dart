import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';

/// 3B (ANSWERS 21:59, book_later_from_home_test red once at 19:11 UTC):
/// the Book later date page shows the earliest slot (now + 30 min on the
/// 5-minute grid, seconds dropped) and Continue checks it against the clock
/// again. When the minute goes from one ending in 0 to one ending in 1 in
/// between, Continue moves the time on and stays (rider-u227, intended;
/// test/book_later/slot_boundary_continue_test.dart). A test that walks
/// through the page for another reason holds one instant instead of the
/// real clock: hh:m0:59 of the coming ten minutes, the last second before
/// that move. Returns the instant held.
DateTime holdScheduleClock() {
  final t0 = DateTime.now().toUtc();
  final held = DateTime.utc(
    t0.year,
    t0.month,
    t0.day,
    t0.hour,
    t0.minute - t0.minute % 10 + 10,
  ).add(const Duration(seconds: 59));
  StockholmSchedule.clock = () => held;
  addTearDown(() => StockholmSchedule.clock = DateTime.now);
  return held;
}
