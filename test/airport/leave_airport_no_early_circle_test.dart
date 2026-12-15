// Fable (E), 2026-12-15: when the pin left an airport, the circle moved
// to the new place at once, with the airport's old price behind it, while
// that place's own price was still on its way: a circle (and "inside": the
// old price kept) before the price it belongs to was known.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import 'airport_search_row_test.dart' show fakeAirports;

/// Inside ARN's radius (its centre on the TEST server: 59.6498, 17.93).
const _atArlanda = LatLng(59.6495, 17.9290);

class _Geocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Arlanda');
}

/// Odenplan, far outside ARN's radius.
const _away = LatLng(59.3429, 18.0496);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(AirportPlaceMemory.clear);

  testWidgets('leaving the airport: no circle until the new price is known', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    final quoteCalls = <LatLng>[];
    final slow = Completer<SetPickupFare?>();
    SetPickupResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<SetPickupResult>(
                  MaterialPageRoute(
                    builder: (_) => SetPickupPage(
                      initialPosition: _atArlanda,
                      initialAddress: 'Arlanda Airport (ARN)',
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
                        totalKr: 590,
                        currency: 'SEK',
                        quoteId: 'q-first',
                        lockMeters: 300,
                      ),
                      payment: const SetPickupPayment(
                        brand: 'cash',
                        name: 'Cash',
                        detail: '',
                      ),
                      brandMark: (_) => const Icon(Icons.credit_card_rounded),
                      onRequote: (pin) async {
                        quoteCalls.add(pin);
                        if (quoteCalls.length > 1) return slow.future;
                        return const SetPickupFare(
                          totalKr: 610,
                          currency: 'SEK',
                          quoteId: 'q-terminal',
                          lockMeters: 300,
                        );
                      },
                      geocoding: _Geocoder(),
                      airports: fakeAirports(),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The terminal choice shows without moving the pin.
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsNothing);
    // No 300 m circle at the airport.
    final map = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    expect(map.circles ?? const <Circle>{}, isEmpty);
    expect(find.textContaining('ARN · '), findsWidgets);
    CustomGoogleMap pinMap() =>
        tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    Set<Circle> circles() => pinMap().circles ?? const <Circle>{};
    expect(circles(), isEmpty, reason: 'no circle at the airport');

    // The rider drags the pin out of the airport; its price is slow.
    pinMap().onCameraMoveStarted?.call();
    pinMap().onCameraMove!(const CameraPosition(target: _away, zoom: 16));
    await tester.pump();
    pinMap().onCameraIdle!();
    var early = 0;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (circles().isNotEmpty) early++;
    }
    expect(quoteCalls.length, greaterThan(1));
    expect(early, 0, reason: 'frames with a circle before its price');

    // The price for the new place arrives: the circle starts there.
    slow.complete(
      const SetPickupFare(
        totalKr: 420,
        currency: 'SEK',
        quoteId: 'q-away',
        lockMeters: 300,
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(circles(), isNotEmpty);
    // Around the pin (it sits a little above the camera target).
    expect(circles().first.center.latitude, closeTo(_away.latitude, 0.003));
    expect(circles().first.center.longitude, closeTo(_away.longitude, 0.003));
    expect(result, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  });
}
