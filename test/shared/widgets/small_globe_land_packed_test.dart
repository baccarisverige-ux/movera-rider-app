// Boss 2026-12-27: cut web bytes with no change to what a rider sees. The
// small globe's land is packed into one short string and unpacked on first
// use; it must be exactly the numbers it was.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/small_globe_land.dart';

import 'small_globe_land_numbers.dart';

void main() {
  test('the packed land unpacks to exactly the same coasts', () {
    expect(smallGlobeLandPacked, isA<String>());
    expect(smallGlobeLand, smallGlobeLandNumbers);
  });
}
