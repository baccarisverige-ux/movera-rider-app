import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_route_fit.dart';

/// Owner 2026-11-30 ("Keep map zoom like that by default"): the searching
/// map frames the whole route, pickup to destination, in the free band
/// between the top buttons and the sheet (or the popup).
void main() {
  const pickup = LatLng(59.1955, 17.6253); // Södertälje
  const dest = LatLng(59.3326, 18.0649); // Stockholm

  test('the whole route is inside the bounds', () {
    final fit = findingRouteFit(
      points: const [pickup, LatLng(59.25, 17.8), dest],
      viewportHeight: 552,
      topObstruction: 123,
      bottomObstruction: 66,
    );
    expect(fit.bounds.contains(pickup), isTrue);
    expect(fit.bounds.contains(dest), isTrue);
  });

  test('room is kept for the top bar and the sheet', () {
    final fit = findingRouteFit(
      points: const [pickup, dest],
      viewportHeight: 852,
      topObstruction: 123,
      bottomObstruction: 258,
    );
    final span = dest.latitude - pickup.latitude;
    final north = fit.bounds.northeast.latitude - dest.latitude;
    final south = pickup.latitude - fit.bounds.southwest.latitude;
    expect(north, greaterThan(0));
    expect(south, greaterThan(north)); // the sheet/popup is taller
    final usable = 852 - 80 - 123 - 258;
    expect(north, closeTo(span * 123 / usable, 1e-9));
    expect(south, closeTo(span * 258 / usable, 1e-9));
  });

  test('pickup and destination close together never zoom to buildings', () {
    final fit = findingRouteFit(
      points: const [pickup, pickup],
      viewportHeight: 552,
      topObstruction: 0,
      bottomObstruction: 0,
    );
    expect(
      fit.bounds.northeast.latitude - fit.bounds.southwest.latitude,
      greaterThanOrEqualTo(0.002 - 1e-9),
    );
  });
}
