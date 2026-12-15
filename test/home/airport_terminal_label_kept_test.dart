// Matrix run on the TEST server (2026-12-15): a destination terminal the
// rider chose ("ARN · Terminals 2 & 3, Stockholm Arlanda") reached the
// categories and Set pickup as "Stockholm Arlanda Airport (ARN), ...": Home
// normalised the label with a geocode, which answers with the airport's
// Google name. A chosen terminal is the place; it is never geocoded again.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/motion/motion_engine.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/home/application/home_controller.dart';

/// What the TEST server's geocode answers for a terminal label.
class _GoogleGeo extends AppGeocoding {
  final asked = <String>[];
  @override
  Future<PlaceResult?> forward(String address) async {
    asked.add(address);
    return PlaceResult(
      address: 'Stockholm Arlanda Airport (ARN), 190 45 Stockholm-Arlanda',
      point: const GeoPoint(59.6493928, 17.9342942),
    );
  }
}

void main() {
  test(
    'a chosen terminal label is kept; other places are still tidied',
    () async {
      final geo = _GoogleGeo();
      final ctl = HomeLocationController(
        location: LocationRepository(),
        geocoding: geo,
        motion: MotionEngine(),
        startCompass: () async => false,
        readCompass: () => null,
        stopCompass: () {},
      );
      addTearDown(ctl.dispose);
      const terminal = 'ARN · Terminals 2 & 3, Stockholm Arlanda';
      expect(await ctl.normaliseAddress(terminal), terminal);
      expect(geo.asked, isEmpty, reason: 'no geocode for a chosen terminal');
      expect(
        await ctl.normaliseAddress('arlanda'),
        startsWith('Stockholm Arlanda Airport'),
      );
      expect(
        isAirportTerminalLabel('CDG · Terminal 2E, Charles de Gaulle'),
        isTrue,
      );
      expect(isAirportTerminalLabel('Arlanda Airport (ARN)'), isFalse);
    },
  );
}
