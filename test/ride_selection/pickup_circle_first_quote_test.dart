// PICKUP-CIRCLE-300, owner FINAL 2026-12-14: "The circle must stay around
// the first location." The pin leaves the first circle (priced again), then
// comes back inside it: Confirm books the FIRST quote (its price), not the
// re-quote from outside and not a fresh price.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/api/api_client.dart';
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
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _origin = LatLng(59.3293, 18.0686);

/// 1 m of latitude in degrees.
const _degPerMeter = 1 / 111195.08;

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('back inside the first circle after a re-quote books the '
      'first quote at its price', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final quotes = _Quotes();
    final selection = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: quotes,
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    final booking = _CaptureBooking();
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Odenplan',
          pickupPosition: _origin,
          destinationPosition: const LatLng(59.3429, 18.0496),
          selection: selection,
          booking: booking,
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Select Movera'));
    await settle(tester, 30);
    expect(find.byType(SetPickupPage), findsOneWidget);
    final map = tester.widget<CustomGoogleMap>(
      find.byKey(const ValueKey('set-pickup-map')),
    );
    final opening = map.initialPosition!;
    Future<void> pinNorth(double meters) async {
      map.onCameraMoveStarted!();
      map.onCameraMove!(
        CameraPosition(
          target: LatLng(
            opening.target.latitude + meters * _degPerMeter,
            opening.target.longitude,
          ),
          zoom: opening.zoom,
        ),
      );
      map.onCameraIdle!();
      await settle(tester, 20);
    }

    final before = quotes.calls;
    await pinNorth(500);
    expect(quotes.calls, before + 1);
    await pinNorth(100);
    // Inside the FIRST circle: no new price.
    expect(quotes.calls, before + 1);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await settle(tester, 40);
    expect(booking.bookings, hasLength(1));
    expect(booking.bookings.single, contains('-FIRST'));
    expect(booking.bookings.single, endsWith(' 300.0'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
