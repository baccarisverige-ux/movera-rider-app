// Plan job 18: the Google logo on the airport map stands on the sheet at
// every height, and the pin still stands over the ground the page works with.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart'
    show pickupPinTipOffset;
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/logo_probe.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(
          File('contracts/fixtures/airport_pickup.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

AirportPickup airportFromFixture(String id) => AirportPickup.fromJson(
  (_fixture()['airports'] as List).firstWhere((a) => a['airportId'] == id),
)!;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GoogleMapsFlutterPlatform previous;
  late FakeMapsPlatform maps;
  setUp(() {
    previous = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = maps = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });
  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  for (final size in const [Size(360, 700), Size(390, 844), Size(402, 874)]) {
    testWidgets('logo on the sheet, pin on its ground: $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: AirportTerminalPage(airport: airportFromFixture('ARN')),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      final s = t.state<AirportTerminalPageState>(
        find.byType(AirportTerminalPage),
      );
      final map = find.byType(CustomGoogleMap);
      final sheet = find.byKey(const ValueKey('airport-sheet-slot'));
      final handle = find.byKey(const ValueKey('airport-sheet-handle'));
      void check(String at) {
        final pad = LogoProbe(t, maps).padding;
        expect(pad.top, pad.bottom);
        final box = t.getRect(map);
        expect(
          box.bottom - pad.bottom,
          closeTo(t.getRect(sheet).top - LogoOverSheet.under, 1),
          reason: 'logo, $at',
        );
        // The ground under the drawn tip, from the box as it stands.
        final view = s.cameraForTest;
        final tip =
            t.getRect(find.byKey(const ValueKey('airport-pin-slot'))).top +
            pickupPinTipOffset;
        final metres =
            156543.03392 *
            math.cos(view.target.latitude * math.pi / 180) /
            math.pow(2, view.zoom);
        final lat =
            view.target.latitude - (tip - box.center.dy) * metres / 111320;
        expect(
          GeoDistance.metersBetween(
            lat,
            view.target.longitude,
            s.pinGround.latitude,
            s.pinGround.longitude,
          ),
          lessThan(3),
          reason: 'pin, $at',
        );
      }

      check('as opened');
      for (final by in [-120.0, -120.0, -200.0, 300.0]) {
        final g = await t.startGesture(t.getCenter(handle));
        for (var i = 0; i < 10; i++) {
          await g.moveBy(Offset(0, by / 10));
          await t.pump(const Duration(milliseconds: 16));
          check('in the drag $by');
        }
        await g.up();
        await t.pump();
        check('dragged $by');
      }
      await t.pumpWidget(const SizedBox());
    });
  }
}
