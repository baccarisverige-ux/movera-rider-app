import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/reservations/presentation/card_renewal_note.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// 3B (ANSWERS 21:59, item 3): the turn of the year in Stockholm time with
/// the phone in another time zone. The card renewal note says the pay-in-car
/// time of a booked ride, "with the day when not today", in the ride's zone
/// (owner decision 9: "Today" is the pickup zone's today). It read "today"
/// and the day from the phone's own clock.
void main() {
  setUpAll(() => L10n.use('en'));

  // 1 January 2027, 03:00 in Stockholm (CET, UTC+1).
  final at = DateTime.utc(2027, 1, 1, 2);

  test('00:30 on New Year night in Stockholm (still 31 Dec on a phone in '
      'New York): the time alone, it is today there', () {
    // 2026-12-31 23:30 UTC = 1 Jan 00:30 in Stockholm, 31 Dec 18:30 in NY.
    final now = DateTime.utc(2026, 12, 31, 23, 30);
    expect(CardRenewalNote.timeOf('Europe/Stockholm', at, now: now), '03:00');
  });

  test('23:30 on 31 December in Stockholm: tomorrow, 1 January', () {
    // 2026-12-31 22:30 UTC = 23:30 in Stockholm.
    final now = DateTime.utc(2026, 12, 31, 22, 30);
    expect(
      CardRenewalNote.timeOf('Europe/Stockholm', at, now: now),
      startsWith('Tomorrow'),
    );
  });
}
