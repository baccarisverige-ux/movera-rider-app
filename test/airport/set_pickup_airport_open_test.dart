// Bug 3 (owner, TestFlight 125 on the TEST server, 2026-12-14): Set pickup
// at Arlanda showed the 300 m circle and never offered the terminal. Owner
// rule: at an airport there is no circle; the rider only picks the
// terminal, and the chosen terminal shows as the pickup.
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(AirportPlaceMemory.clear);

  testWidgets('opened at Arlanda: the terminal screen opens, no circle, and '
      'the chosen terminal is the pickup', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    final quoteCalls = <LatLng>[];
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
    // The terminal shows as the pickup, priced at its point.
    expect(find.textContaining('ARN · '), findsWidgets);
    expect(quoteCalls, hasLength(1));
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(result?.address, startsWith('ARN · '));
    expect(result?.fareQuoteId, 'q-terminal');
    expect(result?.keptQuote, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  });
}
