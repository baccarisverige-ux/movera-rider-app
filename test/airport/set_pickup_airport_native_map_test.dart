// Bug 3 again (owner, TestFlight 127 = 35f5e816, TEST server, 2026-12-15):
// Set pickup at Arlanda showed the 300 m circle and no terminal choice on
// the phone, while the same build on the web (no native map) opened it.
// The native map reports its first camera moves right after the screen
// opens, while the airport's points are still being read: the check then
// saw the pin "moved" (by a hair) and gave up, and nothing checked again.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

/// Where the TEST server geocodes "Arlanda Airport (ARN)" (2026-12-15).
const _pickup = LatLng(59.6493928, 17.9342942);

class _Geocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Arlanda');
}

/// The airport's points answer only when [gate] completes (a real network).
AirportRepository _slowAirports(Completer<void> gate) {
  final fx =
      jsonDecode(
            File('contracts/fixtures/airport_pickup.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final all = (fx['airports'] as List).cast<Map<String, dynamic>>();
  return AirportRepository(
    get: (path) async {
      if (path == AirportRepository.path) {
        return {
          'items': [
            for (final a in all) {...a}..remove('points'),
          ],
        };
      }
      await gate.future;
      return all.firstWhere((a) => path.endsWith(a['airportId'] as String));
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(AirportPlaceMemory.clear);

  for (final idle in [true, false]) {
    testWidgets('the native map moves a hair while the points load '
        '(${idle ? 'then idles' : 'no idle'}): the terminal choice still '
        'opens and there is no circle', (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
      final gate = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: SetPickupPage(
            initialPosition: _pickup,
            initialAddress: 'Arlanda Airport (ARN), Stockholm-Arlanda, Sverige',
            destinationAddress: 'Odenplan',
            destinationPosition: const LatLng(59.3429, 18.0496),
            ride: const SetPickupRide(
              rideId: 'movera',
              name: 'Movera',
              image: 'movera',
              seats: 4,
              etaMin: 5,
              tripMinutes: 40,
              pickupMinutes: 5,
            ),
            fare: const SetPickupFare(
              totalKr: 681,
              currency: 'SEK',
              quoteId: 'q1',
              lockMeters: 300,
            ),
            payment: const SetPickupPayment(
              brand: 'cash',
              name: 'Cash',
              detail: '',
            ),
            brandMark: (_) => const Icon(Icons.credit_card_rounded),
            onRequote: (_) async => const SetPickupFare(
              totalKr: 700,
              currency: 'SEK',
              quoteId: 'q2',
              lockMeters: 300,
            ),
            geocoding: _Geocoder(),
            airports: _slowAirports(gate),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // The native map's first camera report: the same place, recomputed.
      final map = tester.widget<CustomGoogleMap>(
        find.byKey(const ValueKey('set-pickup-map')),
      );
      final camera = map.initialPosition!;
      map.onCameraMove!(
        CameraPosition(
          target: LatLng(
            camera.target.latitude + 0.0000004,
            camera.target.longitude - 0.0000003,
          ),
          zoom: camera.zoom,
        ),
      );
      if (idle) map.onCameraIdle!();
      await tester.pump(const Duration(milliseconds: 50));
      gate.complete();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(AirportTerminalPage), findsOneWidget);
      // Behind it, Set pickup draws no circle at the airport.
      final behind = tester.widget<CustomGoogleMap>(
        find.byKey(const ValueKey('set-pickup-map'), skipOffstage: false),
      );
      expect(behind.circles ?? const <Circle>{}, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 9));
      debugDefaultTargetPlatformOverride = null;
      CustomGoogleMap.debugStandIn = null;
    });
  }
}
