// Owner 2026-12-10 (map cars): Home draws the free cars nearby with the
// presence ping's answer (one request every 15 s, no other), moved like
// real cars, top-view, flat, rotated, fading in.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/home/application/home_presence.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/shared/widgets/map_cars_animator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Home asks every 15 s (was 45 s): presence and cars in one request', () {
    expect(HomePresence.defaultEvery, const Duration(seconds: 15));
  });

  test('the presence ping hands its answer (the cars) to Home', () async {
    final got = <List<NearbyCar>>[];
    final ping = HomePresence.nearbyCars(
      ApiClient(client: InProcessMockClient()),
      onCars: got.add,
    );
    await ping(const GeoPoint(59.3326, 18.0649));
    expect(got, hasLength(1));
    expect(got.single, isNotEmpty);
  });

  test('the cars become top-view markers: flat, rotated, fading in, then '
      'still (the ticker stops)', () async {
    final cars = MapCarsAnimator(idPrefix: 'home-car-');
    addTearDown(cars.dispose);
    cars.feed(const [
      NearbyCar(key: 'a', latitude: 59.33, longitude: 18.06, heading: 90),
      NearbyCar(key: 'b', latitude: 59.331, longitude: 18.061),
    ]);
    // The picture loads, the cars fade in over 0.3 s.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    var markers = cars.markers.value;
    expect(markers.map((m) => m.markerId.value).toSet(), {
      'home-car-a',
      'home-car-b',
    });
    expect(markers.every((m) => m.flat), isTrue);
    expect(
      markers.every((m) => m.anchor.dx == 0.5 && m.anchor.dy == 0.5),
      isTrue,
    );
    await Future<void>.delayed(const Duration(milliseconds: 800));
    markers = cars.markers.value;
    final a = markers.singleWhere((m) => m.markerId.value == 'home-car-a');
    expect(a.alpha, 1);
    expect(a.rotation, closeTo(90, 1));
    // Gone from the next answer: fades out, then is dropped.
    cars.feed(const [
      NearbyCar(key: 'a', latitude: 59.33, longitude: 18.06, heading: 90),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(cars.markers.value.map((m) => m.markerId.value), ['home-car-a']);
  });
}
