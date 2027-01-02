import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/home.dart';

/// Owner 2027-01-02 ("Keep this zoom as default in rider map", measured from his
/// picture): Home opens on the part of town around the rider, zoom 13.77. Without
/// a position it still shows the whole local area, about 10 km at 11.7.
void main() {
  // Web Mercator: metres across a 402 pt wide phone at 59.2° N.
  double across(double zoom) =>
      402 * 156543.03392 * math.cos(59.2 * math.pi / 180) / math.pow(2, zoom);

  test('the opening zoom shows about 2.3 km of town', () {
    expect(homeOpeningZoom, 13.77);
    expect(across(homeOpeningZoom), inInclusiveRange(2250, 2350));
  });

  test('without a position: about 10 km of the city', () {
    expect(homeCityZoom, 11.7);
    expect(across(homeCityZoom) / 1000, inInclusiveRange(9, 11));
  });
}
