import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/home.dart';

/// Owner 2026-12-26 ("Keep zoom like this by default", measured from his
/// picture): Home opens on the streets around the rider, zoom 16.37. Without
/// a position it still shows the whole local area, about 10 km at 11.7.
void main() {
  // Web Mercator: metres across a 402 pt wide phone at 59.2° N.
  double across(double zoom) =>
      402 * 156543.03392 * math.cos(59.2 * math.pi / 180) / math.pow(2, zoom);

  test('the opening zoom shows about 380 m of streets', () {
    expect(homeOpeningZoom, 16.37);
    expect(across(homeOpeningZoom), inInclusiveRange(370, 390));
  });

  test('without a position: about 10 km of the city', () {
    expect(homeCityZoom, 11.7);
    expect(across(homeCityZoom) / 1000, inInclusiveRange(9, 11));
  });
}
