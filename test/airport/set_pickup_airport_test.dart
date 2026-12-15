// AIRPORT-TERMINAL (owner 2026-12-14): when the Set pickup pin comes to rest
// at an enabled airport, the airport screen opens (the pin at the nearest
// terminal point); the chosen point becomes the pickup.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import 'airport_search_row_test.dart' show fakeAirports;

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the pin at Arlanda opens the airport screen at the nearest '
      'terminal, once', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SetPickupPage(
          initialPosition: const LatLng(59.3326, 18.0649),
          initialAddress: 'Drottninggatan 1',
          destinationAddress: 'Odenplan',
          destinationPosition: const LatLng(59.3429, 18.0496),
          ride: const SetPickupRide(
            name: 'Movera',
            image: 'missing.png',
            seats: 4,
            etaMin: 5,
            tripMinutes: 12,
          ),
          fare: const SetPickupFare(totalKr: 226),
          payment: const SetPickupPayment(
            brand: 'cash',
            name: 'Cash',
            detail: '',
          ),
          brandMark: (_) => const SizedBox(),
          geocoding: _SilentGeocoder(),
          airports: fakeAirports(),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final map = tester.widget<CustomGoogleMap>(
      find.byKey(const ValueKey('set-pickup-map')),
    );
    // A move in the city: no airport screen.
    map.onCameraMoveStarted!();
    map.onCameraMove!(
      const CameraPosition(target: LatLng(59.3330, 18.0650), zoom: 16),
    );
    map.onCameraIdle!();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsNothing);
    // The pin rests near Terminal 5 (the fixture is unconfirmed but fixed).
    map.onCameraMoveStarted!();
    map.onCameraMove!(
      const CameraPosition(target: LatLng(59.6490, 17.9237), zoom: 16),
    );
    map.onCameraIdle!();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    final page = tester.state<AirportTerminalPageState>(
      find.byType(AirportTerminalPage),
    );
    expect(page.selected.pointId, 'arn_t5');
    expect(
      tester.widget(find.byKey(const ValueKey('airport-pin'))),
      isA<PickupPin>(),
    );
  });
}
