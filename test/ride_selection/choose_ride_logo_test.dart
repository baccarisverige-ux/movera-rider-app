// Point 18, Choose a ride: the Google logo stands on the sheet in every
// frame of a drag, a swipe and a turn back; the map is not built again.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/logo_probe.dart';

class _Quotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async => RideQuote(
    id: 'q-$rideType',
    rideType: rideType,
    totalMinor: 25900,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'sig',
  );
}

class _NoCars implements NearbyCarsSource {
  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) async =>
      const NearbyCarsAnswer(cars: [], refresh: Duration(seconds: 30));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets('the logo is one part with the sheet, $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final selection = RideSelectionController(quotes: _Quotes());
      addTearDown(selection.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: SelectRide(
            pickupAddress: 'Sergels torg, Stockholm',
            destinationAddress: 'Odenplan, Stockholm',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3429, 18.0496),
            pickupAlreadyConfirmed: true,
            selection: selection,
            nearbyCars: _NoCars(),
          ),
        ),
      );
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final probe = LogoProbe(t, maps);
      final sheet = find.byKey(const ValueKey('select-ride-sheet-handle'));
      expect(probe.gapTo(sheet), closeTo(0, 1), reason: 'as opened');
      final tops = <double>{};
      for (final by in [-260.0, 260.0, 260.0, -170.0, -260.0, 260.0]) {
        expect(await probe.slide(sheet, by), closeTo(0, 1), reason: 'drag $by');
        tops.add(t.getRect(sheet).top.roundToDouble());
      }
      expect(tops.length, 3, reason: 'low, middle and full: $tops');
      expect(await probe.slide(sheet, -240, back: true), closeTo(0, 1));
      expect(await probe.slide(sheet, 150, parts: 4), closeTo(0, 1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 1));
    });
  }
}
