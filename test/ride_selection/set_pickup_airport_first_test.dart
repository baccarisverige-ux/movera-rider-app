// Fable 2026-12-15 (frame log): with the pickup at an airport, the normal
// Set pickup (with its 300 m circle) slid in first and the airport screen
// slid over it after. The airport is now known before Set pickup opens: it
// opens with no circle, and the airport screen arrives in the same frame,
// covering it, so only the airport screen is seen arriving.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import '../airport/airport_search_row_test.dart' show fakeAirports;
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the TEST server geocodes "Arlanda Airport (ARN)".
const _origin = LatLng(59.6493928, 17.9342942);

/// The first price is 300 kr at the pickup; anywhere else costs 42 kr more.
class _Quotes implements QuoteRepository {
  int calls = 0;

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
  }) async {
    calls++;
    final atOrigin =
        pickupPoint == null ||
        (pickupPoint.latitude - _origin.latitude).abs() < 1e-6;
    return RideQuote(
      id: 'q-$rideType-$calls-${atOrigin ? 'FIRST' : 'PIN'}',
      rideType: rideType,
      totalMinor: 30000 + (atOrigin ? 0 : 4200),
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'signature',
      pickupLockMeters: 300,
    );
  }
}

class _CaptureBooking extends BookingController {
  final List<String> bookings = [];

  @override
  Future<String> submitFinding({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    required String paymentMethod,
    String? quoteId,
    String? quoteSignedPayload,
    DateTime? quoteExpiresAt,
    int? quoteTotalMinor,
    String quoteCurrency = 'SEK',
    String? rideTypeLabel,
    String? paymentMethodLabel,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    bool useWalletFirst = false,
    int walletAmountMinor = 0,
    String? agreedQuoteId,
    bool priceAccepted = false,
    Money? cardHoldShown,
  }) async {
    bookings.add('$quoteId $price');
    throw StateError('stop here');
  }
}

Future<void> settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _Geo extends AppGeocoding {
  @override
  Future<PlaceResult?> geocodeAddress(String address) async => null;

  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Arlanda');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AirportPlaceMemory.clear();
  });

  testWidgets('pickup at Arlanda: Select brings the airport screen in the '
      'same frame as Set pickup, and Set pickup never draws a circle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selection = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: _Quotes(),
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Arlanda Airport (ARN), Stockholm-Arlanda, Sverige',
          destinationAddress: 'Odenplan',
          pickupPosition: _origin,
          destinationPosition: const LatLng(59.3429, 18.0496),
          selection: selection,
          booking: _CaptureBooking(),
          geocoding: _Geo(),
          airports: fakeAirports(),
        ),
      ),
    );
    // The categories open; the airport at the pickup is looked up.
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Select Movera'));
    final setPickup = find.byType(SetPickupPage, skipOffstage: false);
    final airport = find.byType(AirportTerminalPage, skipOffstage: false);
    var alone = 0;
    var circles = 0;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (setPickup.evaluate().isEmpty) continue;
      if (airport.evaluate().isEmpty) alone++;
      final map = find.byKey(
        const ValueKey('set-pickup-map'),
        skipOffstage: false,
      );
      if (map.evaluate().isNotEmpty) {
        final circle = tester.widget<CustomGoogleMap>(map).circles;
        if (circle != null && circle.isNotEmpty) circles++;
      }
    }
    expect(alone, 0, reason: 'frames with Set pickup but no airport screen');
    expect(circles, 0, reason: 'frames with a 300 m circle at the airport');
    expect(setPickup, findsOneWidget);
    expect(airport, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
