// Owner 2026-12-12 (dot animation, mockup v3): the rider's "my position"
// dot on the Home map, driven by the map's zoom. Far out: the dot in a
// thin white ring inside a blue accuracy circle. Zooming in: the circle
// shrinks to the dot, the ring grows, the orientation arc and the beam
// come in, then the circle goes inside the dot. Zooming out: the reverse.
// No compass heading: no arc and no beam.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/maps/map_camera_controller.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/motion/motion_engine.dart';
import 'package:movera_rider/features/home/application/home_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/shared/widgets/rider_position_dot.dart';

/// The three markers as the map draws them: circle, pin, beam, centred.
class _DotPainter extends CustomPainter {
  _DotPainter(this.t, this.heading);

  final double t;
  final double? heading;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    RiderPositionDot.paintCircle(canvas, t, c);
    RiderPositionDot.paintPin(canvas, t, c);
    if (heading != null) {
      RiderPositionDot.paintBeam(canvas, t, c, headingDegrees: heading!);
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.t != t || old.heading != heading;
}

Widget _dot(double zoom, {double? heading = 30}) {
  final t = RiderPositionDot.phaseOf(
    RiderPositionDot.stepFor(RiderPositionDot.phaseFor(zoom)),
  );
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: RepaintBoundary(
        child: Container(
          width: 160,
          height: 160,
          color: const Color(0xFFEDEFF2),
          child: CustomPaint(painter: _DotPainter(t, heading)),
        ),
      ),
    ),
  );
}

Future<void> _golden(WidgetTester tester, double zoom, String name) async {
  debugDisableShadows = false;
  await tester.binding.setSurfaceSize(const Size(200, 200));
  await tester.pumpWidget(_dot(zoom));
  await expectLater(
    find.byType(RepaintBoundary).first,
    matchesGoldenFile('goldens/rider_position_dot_$name.png'),
  );
  debugDisableShadows = true;
  await tester.binding.setSurfaceSize(null);
}

HomeLocationController _controller() => HomeLocationController(
  location: LocationRepository(),
  geocoding: AppGeocoding(),
  motion: MotionEngine(),
  startCompass: () async => false,
  readCompass: () => null,
  stopCompass: () {},
);

void main() {
  test('the zoom drives the phase, far 10.5 to near 14.5, clamped', () {
    expect(RiderPositionDot.phaseFor(9), 0);
    expect(RiderPositionDot.phaseFor(10.5), 0);
    expect(RiderPositionDot.phaseFor(12.5), closeTo(0.5, 1e-9));
    // Smoothstep: slow at the ends.
    expect(RiderPositionDot.phaseFor(11.5), closeTo(0.15625, 1e-9));
    expect(RiderPositionDot.phaseFor(14.5), 1);
    expect(RiderPositionDot.phaseFor(21), 1);
    expect(RiderPositionDot.phaseFor(double.nan), 0);
  });

  test('owner (TestFlight 113): the arc is full at the "my position" '
      'zoom and at Home\'s street zoom; the city view is the far look', () {
    final atMyPosition = RiderPositionDot.phaseOf(
      RiderPositionDot.stepFor(RiderPositionDot.phaseFor(recenterZoom)),
    );
    expect(RiderPositionDot.beamOpacity(atMyPosition), 1);
    expect(
      RiderPositionDot.beamOpacity(RiderPositionDot.phaseFor(homeOpeningZoom)),
      1,
    );
    expect(
      RiderPositionDot.beamOpacity(RiderPositionDot.phaseFor(homeCityZoom)),
      0,
    );
  });

  test('reduce motion: only the far and the near look', () {
    for (var z = 10.0; z <= 21; z += 0.25) {
      final t = RiderPositionDot.phaseFor(z, reduceMotion: true);
      expect(t == 0 || t == 1, isTrue, reason: 'zoom $z');
    }
  });

  test('far: a clean blue circle about the dot, thin ring, no arc', () {
    expect(RiderPositionDot.circleRadius(0), RiderPositionDot.circleFar);
    expect(RiderPositionDot.circleOpacity(0), 1);
    expect(RiderPositionDot.ringWidth(0), RiderPositionDot.ringFar);
    expect(RiderPositionDot.beamOpacity(0), 0);
    expect(RiderPositionDot.circleFill.a, closeTo(0.19, 0.005));
    // Owner 2026-12-27 (APPROVED-home-3-sheet-down): the owner's blue
    // (59,108,232), a soft edge and no line round the circle.
    expect(RiderPositionDot.circleEdgeWidth, 0);
    expect(RiderPositionDot.circleSoftEdge, greaterThan(0));
    expect(RiderPositionDot.blue, const Color(0xFF3B6CE8));
  });

  test('the arc and the beam come in before the circle reaches the dot', () {
    // The first step with any beam still has a circle well outside the
    // white ring.
    final first = List.generate(
      RiderPositionDot.steps + 1,
      RiderPositionDot.phaseOf,
    ).firstWhere((t) => RiderPositionDot.beamOpacity(t) > 0);
    final outer =
        RiderPositionDot.dotRadius + RiderPositionDot.ringWidth(first);
    expect(RiderPositionDot.circleRadius(first), greaterThan(outer));
    expect(RiderPositionDot.circleOpacity(first), 1);
  });

  test('near: the circle is inside the dot and gone; arc and beam stay', () {
    expect(RiderPositionDot.circleOpacity(1), 0);
    expect(
      RiderPositionDot.circleRadius(1),
      closeTo(0.6 * RiderPositionDot.dotRadius, 1e-9),
    );
    expect(RiderPositionDot.circleOpacity(0.99), 0);
    expect(RiderPositionDot.ringWidth(1), RiderPositionDot.ringNear);
    expect(RiderPositionDot.beamOpacity(1), 1);
  });

  test('zooming in and out are the same path, reversed', () {
    List<List<double>> look(Iterable<double> zooms) => [
      for (final z in zooms)
        () {
          final t = RiderPositionDot.phaseOf(
            RiderPositionDot.stepFor(RiderPositionDot.phaseFor(z)),
          );
          return [
            RiderPositionDot.circleRadius(t),
            RiderPositionDot.circleOpacity(t),
            RiderPositionDot.ringWidth(t),
            RiderPositionDot.beamOpacity(t),
          ];
        }(),
    ];
    final zin = [for (var z = 9.5; z <= 15.5; z += 0.1) z];
    final into = look(zin);
    final out = look(zin.reversed);
    expect(out, into.reversed.toList());
    // In: the circle only shrinks, the ring only grows; out: the reverse.
    for (var i = 1; i < into.length; i++) {
      expect(into[i][0], lessThanOrEqualTo(into[i - 1][0]));
      expect(into[i][2], greaterThanOrEqualTo(into[i - 1][2]));
      expect(out[i][0], greaterThanOrEqualTo(out[i - 1][0]));
      expect(out[i][2], lessThanOrEqualTo(out[i - 1][2]));
    }
  });

  testWidgets('no compass heading: no beam marker', (tester) async {
    RiderPositionDot.clearCache();
    final near = RiderPositionDot.stepFor(1);
    var ready = 0;
    await tester.runAsync(() async {
      expect(
        RiderPositionDot.iconsFor(near, 2, onReady: () => ready++),
        isNull,
      );
      for (var i = 0; i < 50 && ready == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    final icons = RiderPositionDot.iconsFor(near, 2)!;
    expect(icons.beam, isNull);
    expect(icons.circle, isNull, reason: 'near: the circle is gone');

    final ctl = _controller();
    const at = LatLng(59.33, 18.06);
    ctl.paintUserPuck(target: at, icon: icons.pin, heading: 0);
    expect(
      ctl.markers.map((m) => m.markerId),
      isNot(contains(HomeLocationController.userBeamId)),
    );
  });

  testWidgets('with a heading the beam marker turns to it', (tester) async {
    RiderPositionDot.clearCache();
    final near = RiderPositionDot.stepFor(1);
    var ready = 0;
    await tester.runAsync(() async {
      RiderPositionDot.iconsFor(
        near,
        2,
        headingDegrees: 120,
        onReady: () => ready++,
      );
      for (var i = 0; i < 50 && ready == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    final icons = RiderPositionDot.iconsFor(near, 2, headingDegrees: 120)!;
    expect(icons.beam, isNotNull);
    final ctl = _controller();
    ctl.paintUserPuck(
      target: const LatLng(59.33, 18.06),
      icon: icons.pin,
      heading: 0,
      beamIcon: icons.beam,
      beamRotation: 120,
    );
    final beam = ctl.markers.firstWhere(
      (m) => m.markerId == HomeLocationController.userBeamId,
    );
    expect(beam.rotation, 120);
    expect(beam.anchor, const Offset(0.5, 0.5));
  });

  testWidgets('far: no arc, no beam bitmap yet', (tester) async {
    RiderPositionDot.clearCache();
    late Object? beam;
    await tester.runAsync(() async {
      beam = await RiderPositionDot.beamIcon(0, 2, headingDegrees: 0);
    });
    expect(beam, isNull);
  });

  testWidgets('golden: far (zoom 10)', (tester) async {
    await _golden(tester, 10, 'far');
  });

  testWidgets('golden: mid (zoom 12.9)', (tester) async {
    await _golden(tester, 12.9, 'mid');
  });

  testWidgets('golden: near (zoom 15)', (tester) async {
    await _golden(tester, 15, 'near');
  });

  testWidgets('golden: zooming out from near to mid is the same mid', (
    tester,
  ) async {
    await tester.pumpWidget(_dot(15.5));
    await _golden(tester, 12.9, 'mid');
  });

  testWidgets('golden: near without a compass heading', (tester) async {
    debugDisableShadows = false;
    await tester.binding.setSurfaceSize(const Size(200, 200));
    await tester.pumpWidget(_dot(15, heading: null));
    await expectLater(
      find.byType(RepaintBoundary).first,
      matchesGoldenFile('goldens/rider_position_dot_near_no_heading.png'),
    );
    debugDisableShadows = true;
    await tester.binding.setSurfaceSize(null);
  });
}
