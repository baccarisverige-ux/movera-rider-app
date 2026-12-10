import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/application/nearby_cars_controller.dart';
import 'package:movera_rider/features/ride_selection/data/nearby_cars_repository.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

/// Owner round 2 (contract v0.5.2 §13): the free cars around the pickup on
/// Select ride, gliding between the server's answers.

class _FakeSource implements NearbyCarsSource {
  final answers = <Completer<NearbyCarsAnswer>>[];
  final asked = <GeoPoint>[];

  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) {
    asked.add(point);
    final next = Completer<NearbyCarsAnswer>();
    answers.add(next);
    return next.future;
  }

  void answer(List<NearbyCar> cars, {int refreshSeconds = 5}) =>
      answers.last.complete(
        NearbyCarsAnswer(
          cars: cars,
          refresh: Duration(seconds: refreshSeconds),
        ),
      );

  void fail() => answers.last.completeError(StateError('offline'));
}

const _sergels = GeoPoint(59.3326, 18.0649);

NearbyCar _car(String key, double lat, double lng, {double? heading}) =>
    NearbyCar(key: key, latitude: lat, longitude: lng, heading: heading);

void main() {
  group('the answer', () {
    test('keeps only what is needed, at most 15 cars, each key once', () {
      final answer = NearbyCarsRepository.parse({
        'items': [
          for (var i = 0; i < 20; i++)
            {
              'key': 'car-$i',
              'lat': 59.33 + i / 1000,
              'lng': 18.06,
              'heading': 450,
              'driverId': 'drv_secret',
            },
          {'key': 'car-0', 'lat': 1, 'lng': 1},
        ],
        'refreshSeconds': 5,
      });
      expect(answer.cars, hasLength(15));
      expect(answer.cars.map((c) => c.key).toSet(), hasLength(15));
      expect(answer.cars.first.heading, 90);
      expect(answer.refresh, const Duration(seconds: 5));
    });

    test('reads the trail (encoded, precision 5, 2-12 points); never the '
        'old `path`', () {
      final car = NearbyCar.fromJson({
        'key': 'k',
        'lat': 59.3310,
        'lng': 18.0620,
        'heading': 90,
        // 59.33,18.06 -> 59.331,18.06 -> 59.331,18.062
        'trail': _encode(const [
          [59.3300, 18.0600],
          [59.3310, 18.0600],
          [59.3310, 18.0620],
        ]),
      })!;
      expect(car.trail, hasLength(3));
      expect(car.trail!.last.latitude, closeTo(59.3310, 1e-5));
      expect(car.trail!.last.longitude, closeTo(18.0620, 1e-5));
      final broken = NearbyCar.fromJson({
        'key': 'k',
        'lat': 59.3,
        'lng': 18.0,
        'trail': '~~~',
      })!;
      expect(broken.trail, isNull);
      final old = NearbyCar.fromJson({
        'key': 'k',
        'lat': 59.3,
        'lng': 18.0,
        'path': [
          {'lat': 59.3, 'lng': 18.0},
          {'lat': 59.31, 'lng': 18.0},
        ],
      })!;
      expect(old.trail, isNull);
    });

    test('drops broken cars and keeps the refresh between 3 and 30 s', () {
      final answer = NearbyCarsRepository.parse({
        'items': [
          {'key': '', 'lat': 59, 'lng': 18},
          {'key': 'a', 'lat': 91, 'lng': 18},
          {'key': 'b', 'lat': 'x', 'lng': 18},
          {'key': 'c', 'lat': 59.1, 'lng': 18.1},
          'nonsense',
        ],
        'refreshSeconds': 0.5,
      });
      expect(answer.cars.map((c) => c.key), ['c']);
      expect(answer.cars.single.heading, isNull);
      expect(answer.refresh, NearbyCarsRepository.minRefresh);
      expect(
        NearbyCarsRepository.parse({'refreshSeconds': 600}).refresh,
        NearbyCarsRepository.maxRefresh,
      );
      expect(
        NearbyCarsRepository.parse({}).refresh,
        NearbyCarsRepository.defaultRefresh,
      );
      expect(NearbyCarsRepository.parse({}).cars, isEmpty);
    });

    test('live stability: the cars are asked for at most every 5 s', () {
      // The live server is small; the cars are decoration and must not
      // compete with the trip calls. Whatever the server says, the app
      // keeps to 5-8 s between requests.
      expect(NearbyCarsRepository.minRefresh, const Duration(seconds: 5));
      expect(
        NearbyCarsRepository.defaultRefresh.inSeconds,
        inInclusiveRange(5, 8),
      );
      expect(
        NearbyCarsRepository.parse({'refreshSeconds': 1}).refresh,
        const Duration(seconds: 5),
      );
      expect(
        NearbyCarsRepository.parse({'refreshSeconds': 0.3}).refresh,
        const Duration(seconds: 5),
      );
    });
  });

  group('the controller', () {
    testWidgets(
      'asks for the pickup, then again after refreshSeconds, never twice at once',
      (tester) async {
        final source = _FakeSource();
        final cars = NearbyCarsController(source: source);
        cars.watch(_sergels);
        cars.watch(_sergels);
        expect(source.asked, hasLength(1));
        await tester.pump(const Duration(seconds: 10));
        expect(
          source.asked,
          hasLength(1),
          reason: 'the first answer is still on its way',
        );
        source.answer([_car('a', 59.333, 18.065)], refreshSeconds: 4);
        await tester.pump();
        expect(cars.frames().single.key, 'a');
        await tester.pump(const Duration(seconds: 3));
        expect(source.asked, hasLength(1));
        await tester.pump(const Duration(seconds: 1));
        expect(source.asked, hasLength(2));
        cars.dispose();
      },
    );

    // Owner 2026-12-10 (map cars): cars move like real cars ([CarTrack]).
    testWidgets('a short move along its heading glides; a move across '
        'blocks holds, then fades there; a far jump fades', (tester) async {
      var now = DateTime(2026, 10, 25, 9);
      final source = _FakeSource();
      final cars = NearbyCarsController(
        source: source,
        clock: () => now,
        glide: const Duration(seconds: 1),
      );
      cars.watch(_sergels);
      source.answer([
        _car('a', 59.3300, 18.0600, heading: 0),
        _car('b', 59.3300, 18.0600, heading: 0),
        _car('c', 59.3300, 18.0600, heading: 0),
      ]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(seconds: 5));
      cars.frames();
      source.answer([
        // 22 m north, along its heading: glides.
        _car('a', 59.3302, 18.0600, heading: 0),
        // 11 km away: fades there.
        _car('b', 59.4300, 18.0600),
        // 111 m east (sideways): holds, then fades there.
        _car('c', 59.3300, 18.0618),
      ]);
      await tester.pump();
      Map<String, NearbyCarFrame> at(int ms) {
        now = now.add(Duration(milliseconds: ms));
        return {for (final f in cars.frames()) f.key: f};
      }

      final early = at(150);
      expect(early['c']!.longitude, closeTo(18.0600, 1e-9), reason: 'holds');
      expect(early['c']!.alpha, lessThan(1), reason: 'fading out');
      expect(early['b']!.latitude, closeTo(59.3300, 1e-9));
      final half = at(350);
      expect(half['a']!.latitude, inExclusiveRange(59.3300, 59.3302));
      expect(
        half['b']!.latitude,
        closeTo(59.4300, 1e-9),
        reason: 'faded there',
      );
      expect(half['c']!.longitude, closeTo(18.0618, 1e-9));
      expect(cars.gliding(), isTrue);
      final done = at(1500);
      expect(done['a']!.latitude, closeTo(59.3302, 1e-9));
      expect(done['a']!.heading, closeTo(0, 0.5));
      // No heading from the server: it points where it went (east).
      expect(done['c']!.heading, closeTo(90, 1));
      expect(done.values.every((f) => f.alpha == 1), isTrue);
      expect(cars.gliding(), isFalse);
      cars.dispose();
    });

    testWidgets('a car with a road trail from the server drives it', (
      tester,
    ) async {
      var now = DateTime(2026, 10, 25, 9);
      final source = _FakeSource();
      final cars = NearbyCarsController(
        source: source,
        clock: () => now,
        glide: const Duration(seconds: 4),
      );
      cars.watch(_sergels);
      source.answer([_car('a', 59.3300, 18.0600, heading: 0)]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(seconds: 5));
      cars.frames();
      // North 111 m, then a right turn, east 114 m.
      source.answer([
        NearbyCar(
          key: 'a',
          latitude: 59.3310,
          longitude: 18.0620,
          heading: 90,
          // The server's trail ends at the new place (contract: `trail`).
          trail: const [
            GeoPoint(59.3300, 18.0600),
            GeoPoint(59.3310, 18.0600),
            GeoPoint(59.3310, 18.0620),
          ],
        ),
      ]);
      await tester.pump();
      var east = false;
      for (var ms = 0; ms <= 4200; ms += 100) {
        now = now.add(const Duration(milliseconds: 100));
        final f = cars.frames().single;
        // On the road: the north street (lng 18.0600) or the east street
        // (lat 59.3310), never across the block.
        final onNorth = (f.longitude - 18.0600).abs() < 0.0002;
        final onEast = (f.latitude - 59.3310).abs() < 0.0001;
        expect(onNorth || onEast, isTrue, reason: 'at $ms ms: $f');
        if (onEast && !onNorth) east = true;
      }
      expect(east, isTrue);
      final f = cars.frames().single;
      expect(f.latitude, closeTo(59.3310, 1e-6));
      expect(f.longitude, closeTo(18.0620, 1e-6));
      expect(f.heading, closeTo(90, 1));
      cars.dispose();
    });

    testWidgets('a trail more than 30 m from where the car is drawn: the '
        'car fades to its new place, no slide', (tester) async {
      var now = DateTime(2026, 10, 25, 9);
      final source = _FakeSource();
      final cars = NearbyCarsController(
        source: source,
        clock: () => now,
        glide: const Duration(seconds: 4),
      );
      cars.watch(_sergels);
      source.answer([_car('a', 59.3300, 18.0600, heading: 0)]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(seconds: 5));
      cars.frames();
      // The trail starts 220 m east of the drawn car.
      source.answer([
        const NearbyCar(
          key: 'a',
          latitude: 59.3310,
          longitude: 18.0660,
          trail: [GeoPoint(59.3300, 18.0640), GeoPoint(59.3310, 18.0660)],
        ),
      ]);
      await tester.pump();
      now = now.add(const Duration(milliseconds: 150));
      var f = cars.frames().single;
      expect(f.longitude, closeTo(18.0600, 1e-9), reason: 'holds');
      expect(f.alpha, lessThan(1), reason: 'fading out');
      now = now.add(const Duration(milliseconds: 400));
      f = cars.frames().single;
      expect(f.longitude, closeTo(18.0660, 1e-9), reason: 'faded there');
      cars.dispose();
    });

    testWidgets('a car missing from the next answer fades out, then is gone', (
      tester,
    ) async {
      var now = DateTime(2026, 10, 25, 9);
      final source = _FakeSource();
      final cars = NearbyCarsController(source: source, clock: () => now);
      cars.watch(_sergels);
      source.answer([
        _car('a', 59.33, 18.06, heading: 90),
        _car('b', 59.34, 18.06, heading: 90),
      ]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      now = now.add(const Duration(seconds: 5));
      source.answer([_car('b', 59.34, 18.06)]);
      await tester.pump();
      now = now.add(const Duration(milliseconds: 150));
      final fading = {for (final f in cars.frames()) f.key: f};
      expect(fading['a']!.alpha, closeTo(0.5, 0.05));
      now = now.add(const Duration(milliseconds: 200));
      expect(cars.frames().map((f) => f.key), ['b']);
      cars.dispose();
    });

    testWidgets(
      'a failure keeps the cars and asks again later, slower each time',
      (tester) async {
        final source = _FakeSource();
        final cars = NearbyCarsController(source: source);
        cars.watch(_sergels);
        source.answer([_car('a', 59.33, 18.06)]);
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        source.fail();
        await tester.pump();
        expect(cars.frames(), hasLength(1));
        await tester.pump(const Duration(seconds: 4));
        expect(source.asked, hasLength(2));
        await tester.pump(const Duration(seconds: 1));
        expect(source.asked, hasLength(3));
        source.fail();
        await tester.pump();
        await tester.pump(const Duration(seconds: 9));
        expect(source.asked, hasLength(3));
        await tester.pump(const Duration(seconds: 1));
        expect(source.asked, hasLength(4));
        cars.dispose();
      },
    );

    testWidgets(
      'pause stops asking; resume asks at once; dispose stops for good',
      (tester) async {
        final source = _FakeSource();
        final cars = NearbyCarsController(source: source);
        cars.watch(_sergels);
        source.answer(const []);
        await tester.pump();
        cars.pause();
        await tester.pump(const Duration(minutes: 1));
        expect(source.asked, hasLength(1));
        cars.resume();
        expect(source.asked, hasLength(2));
        source.answer(const []);
        await tester.pump();
        cars.dispose();
        await tester.pump(const Duration(minutes: 1));
        expect(source.asked, hasLength(2));
      },
    );

    testWidgets('a pickup far away starts over and asks for the new place', (
      tester,
    ) async {
      final source = _FakeSource();
      final cars = NearbyCarsController(source: source);
      cars.watch(_sergels);
      source.answer([_car('a', 59.333, 18.065)]);
      await tester.pump();
      const sodertalje = GeoPoint(59.1955, 17.6253);
      cars.watch(sodertalje);
      expect(cars.frames(), isEmpty);
      expect(source.asked.last, sodertalje);
      cars.dispose();
    });
  });

  group('the demo cars', () {
    test(
      'seven cars near the point, rounded, with day-stable keys, moving',
      () {
        final t0 = DateTime.utc(2026, 10, 25, 9);
        final first = InProcessMockClient.demoNearbyCars(59.3326, 18.0649, t0);
        final later = InProcessMockClient.demoNearbyCars(
          59.3326,
          18.0649,
          t0.add(const Duration(seconds: 5)),
        );
        expect(first, hasLength(7));
        expect(first.map((c) => c['key']), later.map((c) => c['key']));
        for (final car in first) {
          expect(car.keys.toSet(), {'key', 'lat', 'lng', 'heading'});
          final lat = car['lat'] as double;
          expect(lat, double.parse(lat.toStringAsFixed(4)));
          expect((lat - 59.3326).abs(), lessThan(0.03));
          final heading = car['heading'] as double;
          expect(heading, inInclusiveRange(0, 360));
        }
        var moved = 0;
        for (var i = 0; i < 7; i++) {
          if (first[i]['lat'] != later[i]['lat'] ||
              first[i]['lng'] != later[i]['lng']) {
            moved++;
          }
        }
        expect(moved, greaterThan(3));
      },
    );
  });

  group('the car on the map', () {
    test(
      'faces right going east, is mirrored going west, and tilts at most 25°',
      () {
        expect(NearbyCarMarker.pose(null), (mirrored: false, rotation: 0.0));
        expect(NearbyCarMarker.pose(90), (mirrored: false, rotation: 0.0));
        expect(NearbyCarMarker.pose(270), (mirrored: true, rotation: 0.0));
        expect(NearbyCarMarker.pose(60), (mirrored: false, rotation: -25.0));
        expect(NearbyCarMarker.pose(100), (mirrored: false, rotation: 10.0));
        expect(NearbyCarMarker.pose(300), (mirrored: true, rotation: 25.0));
        expect(NearbyCarMarker.pose(-90), (mirrored: true, rotation: 0.0));
      },
    );
  });
}

/// Google encoded polyline, precision 5 (as the server sends `trail`).
String _encode(List<List<double>> points) {
  final out = StringBuffer();
  var lat = 0;
  var lng = 0;
  void value(int v) {
    var x = v < 0 ? ~(v << 1) : v << 1;
    while (x >= 0x20) {
      out.writeCharCode((0x20 | (x & 0x1f)) + 63);
      x >>= 5;
    }
    out.writeCharCode(x + 63);
  }

  for (final p in points) {
    final la = (p[0] * 1e5).round();
    final ln = (p[1] * 1e5).round();
    value(la - lat);
    value(ln - lng);
    lat = la;
    lng = ln;
  }
  return out.toString();
}
