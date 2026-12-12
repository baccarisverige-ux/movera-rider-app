// Owner 2026-12-12 (TestFlight 113: "I can't see the arc"): the dot's
// orientation arc needs a real direction. The phone's compass (iOS
// CLHeading, Android rotation vector, through flutter_compass) gives it;
// without one, the GPS course does only while the rider moves faster than
// 1.5 m/s. A still phone with no compass shows no arc.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/motion/motion_engine.dart';
import 'package:movera_rider/features/home/application/home_controller.dart';
import 'package:movera_rider/shared/services/device_heading.dart'
    as heading_service;
import 'package:movera_rider/shared/services/device_heading_native.dart'
    as native_heading;

Position _fix({double heading = 90, double speed = 0, int second = 0}) =>
    Position(
      latitude: 59.33 + second * 0.0001,
      longitude: 18.06,
      timestamp: DateTime.utc(2026, 12, 12, 12, 0, second),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: heading,
      headingAccuracy: 5,
      speed: speed,
      speedAccuracy: 1,
    );

class _Location extends LocationRepository {
  final stream = StreamController<Position>.broadcast();

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      stream.stream;
}

class _Geocoding extends GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;

  @override
  Future<String?> reverse(GeoPoint point) async => null;
}

HomeLocationController _controller(
  _Location location, {
  double? Function()? compass,
}) => HomeLocationController(
  location: location,
  geocoding: _Geocoding(),
  motion: MotionEngine(),
  startCompass: () async => compass != null,
  readCompass: compass ?? () => null,
  stopCompass: () {},
);

void main() {
  testWidgets('the compass gives the arc its direction, standing still', (
    tester,
  ) async {
    final ctl = _controller(_Location(), compass: () => 200);
    final seen = <double>[];
    expect(
      await ctl.startHeading(isMounted: () => true, onHeading: seen.add),
      isTrue,
    );
    ctl.pollHeading();
    expect(ctl.hasCompassHeading, isTrue);
    expect(ctl.hasArcHeading, isTrue);
    expect(ctl.heading, isNot(0));
    expect(seen, isNotEmpty);
    ctl.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('no compass, standing still: no arc', (tester) async {
    final location = _Location();
    final ctl = _controller(location);
    ctl.startTracking(isMounted: () => true, onFix: (_, __) {});
    location.stream.add(_fix(heading: 0, speed: 0));
    await tester.pump(const Duration(seconds: 1));
    expect(ctl.hasArcHeading, isFalse);
    location.stream.add(_fix(heading: -1, speed: 0.4, second: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(ctl.hasArcHeading, isFalse);
    ctl.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('no compass, moving faster than 1.5 m/s: the GPS course, '
      'and the arc goes again when the rider stops', (tester) async {
    final location = _Location();
    final ctl = _controller(location);
    ctl.startTracking(isMounted: () => true, onFix: (_, __) {});
    location.stream.add(_fix(heading: 135, speed: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(ctl.hasArcHeading, isTrue);
    expect(ctl.hasCompassHeading, isFalse);
    expect(ctl.heading, 135);

    location.stream.add(_fix(heading: 135, speed: 1.5, second: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(ctl.hasArcHeading, isFalse);
    ctl.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a compass sample takes over from the GPS course', (
    tester,
  ) async {
    final location = _Location();
    final ctl = _controller(location, compass: () => 20);
    ctl.startTracking(isMounted: () => true, onFix: (_, __) {});
    location.stream.add(_fix(heading: 135, speed: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(ctl.hasCourseHeading, isTrue);
    await ctl.startHeading(isMounted: () => true, onHeading: (_) {});
    ctl.pollHeading();
    expect(ctl.hasCompassHeading, isTrue);
    expect(ctl.hasCourseHeading, isFalse);
    expect(ctl.hasArcHeading, isTrue);
    ctl.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  test('the native compass is only on iOS and Android; on the test VM it '
      'behaves as the old stub (no compass, no invented heading)', () async {
    expect(heading_service.headingTrackingSupported, isFalse);
    expect(await heading_service.startHeadingTracking(), isFalse);
    expect(heading_service.currentHeading(), isNull);
  });

  test('compass headings are kept in 0..360; a missing one is no '
      'heading', () {
    expect(native_heading.normaliseCompassHeading(null), isNull);
    expect(native_heading.normaliseCompassHeading(double.nan), isNull);
    expect(native_heading.normaliseCompassHeading(-90), 270);
    expect(native_heading.normaliseCompassHeading(370), 10);
    expect(native_heading.normaliseCompassHeading(45), 45);
  });
}
