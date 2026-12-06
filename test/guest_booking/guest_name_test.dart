// Guest booking R1 (contract v0.18.205, contract.json#guestBooking.nameRules):
// the Dart validator runs EVERY case of contracts/fixtures/guest_booking.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/guest_booking/domain/guest_name.dart';

void main() {
  final fixture =
      jsonDecode(
            File('contracts/fixtures/guest_booking.json').readAsStringSync(),
          )
          as Map<String, dynamic>;

  group('accepted: input -> the stored form', () {
    for (final c in (fixture['accepted'] as List).cast<Map>()) {
      test(jsonEncode(c['in']), () {
        expect(GuestName.normalise(c['in']), c['stored']);
      });
    }
  });

  group('rejected', () {
    for (final c in fixture['rejected'] as List) {
      test(jsonEncode(c), () {
        expect(GuestName.normalise(c), isNull);
      });
    }
  });

  test('absent: null is no guest (never an error)', () {
    for (final c in fixture['absent'] as List) {
      expect(GuestName.normalise(c), isNull);
      expect(GuestName.isAbsent(c), isTrue);
    }
  });

  test('first + optional last name joins with one space', () {
    expect(GuestName.join('Ali', ''), 'Ali');
    expect(GuestName.join(' Ali ', ' Omar '), 'Ali Omar');
  });
}
