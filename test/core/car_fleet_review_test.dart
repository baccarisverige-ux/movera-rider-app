// Merge review of claude/map-cars-topview (Fable): M1, M2, L1, L2.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/car_fleet.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

const _origin = GeoPoint(59.3300, 18.0600);
final _frame = MeterFrame(_origin);

FleetCar _car(MeterPoint at, {double? heading = 0}) =>
    (key: 'a', at: _frame.toGeo(at), heading: heading, trail: null);

void main() {
  testWidgets('M1: a move spreads over the time since the last answer '
      '(Home every 15 s), not about 1 s', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final fleet = CarFleet(onFrame: () {});
    fleet.feed([_car(const MeterPoint(0, 0))], origin: _origin);
    await tester.pump(const Duration(seconds: 15));
    fleet.feed([_car(const MeterPoint(0, 30))]);
    double y() => _frame.toMeters(fleet.poses().single.at).y;
    await tester.pump(const Duration(seconds: 4));
    expect(y(), inExclusiveRange(1, 25), reason: 'still on its way at 4 s');
    await tester.pump(const Duration(seconds: 12));
    expect(y(), closeTo(30, 0.01), reason: 'there by the next answer');
    expect(fleet.settled, isTrue);
    fleet.dispose();
  });

  testWidgets('M1: no frames are drawn while the cars stand still', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    var frames = 0;
    final fleet = CarFleet(onFrame: () => frames++);
    fleet.feed([_car(const MeterPoint(0, 0))], origin: _origin);
    await tester.pump(const Duration(seconds: 1));
    final settledAt = frames;
    await tester.pump(const Duration(seconds: 10));
    expect(frames, settledAt);
    fleet.dispose();
  });

  test('M2: a car beside a trail drives onto it, no jump', () {
    final car = CarTrack(const MeterPoint(10, 0), heading: 0, now: 0);
    car.pose(1);
    final trail = CarPath(const [MeterPoint(0, -20), MeterPoint(0, 80)]);
    expect(car.followTrail(trail, 10, 1), isTrue);
    final first = car.pose(1.033).position;
    expect((first - const MeterPoint(10, 0)).length, lessThan(1));
    final end = car.pose(11).position;
    expect((end - const MeterPoint(0, 80)).length, lessThan(0.5));
    // On its way it never steps more than a few metres a frame.
    var last = first;
    for (var t = 1.066; t < 11; t += 0.033) {
      final p = car.pose(t).position;
      expect((p - last).length, lessThan(3), reason: 'at $t s');
      last = p;
    }
  });

  test('L1: a car back in the answer while fading out stays', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 0, now: 0);
    car.pose(1);
    car.leave(1);
    final half = car.pose(1.15).alpha;
    car.stay(1.15);
    expect(car.pose(1.15).alpha, closeTo(half, 0.01), reason: 'no blink');
    expect(car.pose(1.6).alpha, 1);
    expect(car.gone(5), isFalse);
  });

  test('L1: in the fleet, a car missing once and back is never dropped', () {
    final fleet = CarFleet(onFrame: () {});
    fleet.feed([_car(const MeterPoint(0, 0))], origin: _origin);
    fleet.feed(const []);
    fleet.feed([_car(const MeterPoint(0, 0))]);
    expect(fleet.poses(), hasLength(1));
    fleet.dispose();
  });

  test('L2: a picture that failed to load is not kept', () async {
    final cache = <int, Future<int>>{};
    Future<int> ask(Future<int> Function() load) => cache.putIfAbsent(
      1,
      () => MoveraVehicleMarker.forgetOnError(load(), (_) => cache.remove(1)),
    );
    await expectLater(
      ask(() => Future.error(StateError('offline'))),
      throwsStateError,
    );
    await Future<void>.delayed(Duration.zero);
    expect(cache, isEmpty, reason: 'the next ask loads it again');
    expect(await ask(() async => 7), 7);
    expect(cache, hasLength(1));
  });
}
