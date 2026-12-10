// Owner TestFlight 2026-12-10 (Choose a ride, Södertälje): a car on an
// east-west road (Klockarvägen) came with no server heading and was drawn
// at 0°, pointing north across the street. A missing heading is never 0°.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/application/nearby_cars_controller.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';

class _Source implements NearbyCarsSource {
  final answers = <Completer<NearbyCarsAnswer>>[];

  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) {
    final next = Completer<NearbyCarsAnswer>();
    answers.add(next);
    return next.future;
  }

  void answer(List<NearbyCar> cars) => answers.last.complete(
    NearbyCarsAnswer(cars: cars, refresh: const Duration(seconds: 5)),
  );
}

// Södertälje; an east-west street through the pickup.
const _pickup = GeoPoint(59.1955, 17.6253);
const _westEnd = GeoPoint(59.1955, 17.6200);
const _eastEnd = GeoPoint(59.1955, 17.6300);

NearbyCar _car(double lat, double lng, {double? heading}) =>
    NearbyCar(key: 'k', latitude: lat, longitude: lng, heading: heading);

void main() {
  group('roadBearing', () {
    const eastWest = [MeterPoint(-100, 0), MeterPoint(100, 0)];
    test('a car within 20 m of a line faces along it', () {
      expect(roadBearing(const MeterPoint(10, 12), [eastWest]), 90);
      expect(roadBearing(const MeterPoint(10, 25), [eastWest]), isNull);
    });

    test('of the two directions, the one nearer the last heading', () {
      expect(roadBearing(const MeterPoint(0, 5), [eastWest], prefer: 250), 270);
      expect(roadBearing(const MeterPoint(0, 5), [eastWest], prefer: 60), 90);
    });

    test('the nearest line wins', () {
      const northSouth = [MeterPoint(15, -100), MeterPoint(15, 100)];
      expect(roadBearing(const MeterPoint(12, 3), [eastWest, northSouth]), 0);
    });
  });

  group('CarTrack without a heading', () {
    test('it is not drawn at 0°: it waits hidden for its heading', () {
      final car = CarTrack(const MeterPoint(0, 0), now: 0);
      expect(car.headingKnown, isFalse);
      expect(car.pose(1).alpha, 0);
      expect(car.settled(1), isTrue, reason: 'no redraws while it waits');
    });

    test('its first move gives the heading; it then fades in', () {
      final car = CarTrack(const MeterPoint(0, 0), now: 0);
      car.pose(1);
      car.moveTo(const MeterPoint(30, 0), 1);
      expect(car.headingKnown, isTrue);
      final p = car.pose(1.4);
      expect(p.heading, closeTo(90, 0.5));
      expect(p.position.x, 30);
      expect(p.alpha, 1);
    });

    test('a heading later on fades it in, already facing it', () {
      final car = CarTrack(const MeterPoint(0, 0), now: 0);
      car.moveTo(const MeterPoint(0, 0), 2, heading: 270);
      expect(car.pose(2).heading, closeTo(270, 0.01));
      expect(car.pose(2.3).alpha, closeTo(1, 1e-9));
    });

    test('with no heading again it keeps the last one it had', () {
      final car = CarTrack(const MeterPoint(0, 0), heading: 90, now: 0);
      car.pose(1);
      car.moveTo(const MeterPoint(0, 0), 5);
      expect(car.pose(6).heading, closeTo(90, 0.5));
    });

    test('the old 0° fallback is kept behind a flag', () {
      CarTrack.hideUntilHeading = false;
      addTearDown(() => CarTrack.hideUntilHeading = true);
      final car = CarTrack(const MeterPoint(0, 0), now: 0);
      expect(car.pose(0.3).alpha, 1);
      expect(car.pose(0.3).heading, 0);
    });
  });

  group('Choose a ride', () {
    testWidgets(
      'a car on the route line faces along it (east-west), not north',
      (tester) async {
        final source = _Source();
        final cars = NearbyCarsController(
          source: source,
          roads: () => [
            [_westEnd, _eastEnd],
          ],
        );
        cars.watch(_pickup);
        // 5 m north of the street, no heading from the server.
        source.answer([_car(59.19555, 17.6260)]);
        await tester.pump();
        final car = cars.frames(DateTime.now().add(const Duration(seconds: 1)));
        expect(car.single.heading, anyOf(closeTo(90, 0.5), closeTo(270, 0.5)));
        expect(car.single.heading, isNot(closeTo(0, 30)));
        cars.dispose();
      },
    );

    testWidgets('a car far from every line and never moved is not shown', (
      tester,
    ) async {
      final source = _Source();
      final cars = NearbyCarsController(
        source: source,
        roads: () => [
          [_westEnd, _eastEnd],
        ],
      );
      cars.watch(_pickup);
      source.answer([_car(59.1975, 17.6260)]); // 220 m north of the street
      await tester.pump();
      final car = cars.frames(DateTime.now().add(const Duration(seconds: 1)));
      expect(car.single.alpha, 0);
      expect(cars.gliding(), isFalse);
      cars.dispose();
    });
  });
}
