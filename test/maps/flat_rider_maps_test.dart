// Owner 2026-12-10: every rider map is flat, straight from the top. No
// tilt follows the zoom, the rider cannot tilt by hand, no 3D buildings.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

const _stockholm = LatLng(59.3293, 18.0686);

void main() {
  test('the flat rule is on', () {
    expect(riderMapsFlat, isTrue);
  });

  test('no camera pose leans at any zoom', () {
    for (var zoom = 2.0; zoom <= 21; zoom += 0.25) {
      expect(tiltForZoom(zoom), 0, reason: 'zoom $zoom');
      expect(
        withZoomTilt(CameraPosition(target: _stockholm, zoom: zoom)).tilt,
        0,
      );
      expect(
        tiltNeedsEasing(CameraPosition(target: _stockholm, zoom: zoom)),
        isFalse,
      );
    }
    final view = MapView()
      ..tiltWithZoom = true
      ..supportsTilt = true;
    expect(view.tiltFor(17), 0);
    final fit = tiltedFitCamera(
      southwest: const LatLng(59.32, 18.06),
      northeast: const LatLng(59.33, 18.07),
      width: 400,
      height: 800,
      padding: 40,
    );
    expect(fit!.tilt, 0);
  });

  // Every screen's map is a CustomGoogleMap, so the map widget itself
  // enforces the rule, whatever a screen passes.
  for (final asks in [true, false]) {
    testWidgets('a map asked for tilt=$asks / buildings=$asks is flat', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomGoogleMap(
              cloudMapId: '',
              initialPosition: const CameraPosition(
                target: _stockholm,
                zoom: 18,
                tilt: 45,
                bearing: 30,
              ),
              tiltGesturesEnabled: asks,
              buildingsEnabled: asks,
              tiltWithZoom: asks,
            ),
          ),
        ),
      );
      final map = tester.widget<GoogleMap>(find.byType(GoogleMap));
      expect(map.tiltGesturesEnabled, isFalse);
      expect(map.buildingsEnabled, isFalse);
      expect(map.initialCameraPosition.tilt, 0);
      // Zoom, pan and rotation stay as they are.
      expect(map.initialCameraPosition.zoom, 18);
      expect(map.initialCameraPosition.bearing, 30);
      expect(map.zoomGesturesEnabled, isTrue);
      expect(map.scrollGesturesEnabled, isTrue);
      expect(map.rotateGesturesEnabled, isTrue);
    });
  }

  test('every map in the app is a CustomGoogleMap', () {
    final direct = <String>[];
    final screens = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      final path = file.path.replaceAll(r'\', '/');
      if (RegExp(r'(?<![\w.])GoogleMap\(').hasMatch(source) &&
          !path.endsWith('shared/widgets/custom_google_map.dart')) {
        direct.add(path);
      }
      if (source.contains('CustomGoogleMap(') &&
          !path.endsWith('shared/widgets/custom_google_map.dart')) {
        screens.add(path);
      }
    }
    expect(direct, isEmpty, reason: 'a GoogleMap outside CustomGoogleMap');
    // The screens with a map (Home, pickup, confirm pickup, select ride,
    // finding drivers, waiting/trip, past ride, schedule ride).
    expect(screens.length, greaterThanOrEqualTo(8));
  });
}
