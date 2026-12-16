// Fable 2026-12-15 (frame log, 600 ms latency): after Select, Set pickup
// waited up to 1.5 s for Home's point (saved places + a geocode) before it
// opened. Home's point is now asked when the categories open and used when
// known; Select never waits for it.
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
import 'package:movera_rider/features/booking/application/booking_controller.dart';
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

const _origin = LatLng(59.3293, 18.0686);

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

/// Home's geocode answers after 800 ms (a slow server).
class _SlowGeo extends AppGeocoding {
  int asked = 0;
  @override
  Future<PlaceResult?> geocodeAddress(String address) async {
    asked++;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return const PlaceResult(
      address: 'Odenplan, Stockholm',
      point: GeoPoint(59.3429, 18.0496),
    );
  }

  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Klockarvägen 37');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(
    () => SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_home_address': 'Odenplan, Stockholm',
    }),
  );

  testWidgets('Select opens Set pickup at once, without waiting for Home', (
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
    final geo = _SlowGeo();
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Odenplan',
          pickupPosition: _origin,
          destinationPosition: const LatLng(59.3429, 18.0496),
          selection: selection,
          booking: _CaptureBooking(),
          geocoding: geo,
        ),
      ),
    );
    // The categories open and settle (the Home lookup may still run).
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Select Movera'));
    var frames = 0;
    final setPickup = find.byType(SetPickupPage, skipOffstage: false);
    while (setPickup.evaluate().isEmpty && frames < 200) {
      await tester.pump(const Duration(milliseconds: 16));
      frames++;
    }
    expect(setPickup, findsOneWidget);
    expect(frames * 16, lessThan(250), reason: 'ms from Select to Set pickup');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
