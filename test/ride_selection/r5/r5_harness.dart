// CHOOSE-RIDE-REDESIGN R-5: shared set-up for the sheet/map tests (not a
// test).
import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';

/// The catalog's quotes with a pickup time per ride ([etaMinutes], else
/// [fallbackEta]; null: the server sends none, so the row shows no time).
class R5Quotes implements QuoteRepository {
  R5Quotes({this.etaMinutes = const {}, this.fallbackEta, this.tripSeconds});

  final Map<String, int?> etaMinutes;
  final int? fallbackEta;
  final int? tripSeconds;
  final CatalogQuoteRepository _inner = CatalogQuoteRepository();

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
    final q = await _inner.quote(
      rideType: rideType,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      pickup: pickup,
      destination: destination,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
      stops: stops,
    );
    final eta = etaMinutes.containsKey(rideType)
        ? etaMinutes[rideType]
        : fallbackEta;
    return RideQuote(
      id: q.id,
      rideType: q.rideType,
      totalMinor: q.totalMinor,
      currency: q.currency,
      // The app's clock (a test may pin it): fresh for 30 min.
      expiresAt: ServerClock.now().add(const Duration(minutes: 30)),
      baseMinor: q.baseMinor,
      signedPayload: q.signedPayload,
      tripSeconds: tripSeconds ?? q.tripSeconds,
      pickupEtaSeconds: eta == null ? null : eta * 60,
    );
  }
}

/// The selected row's "N min" text (null: the row shows no minutes).
String? r5RowMinutes(WidgetTester tester, String rideId) {
  final f = find.byKey(ValueKey('select-ride-minutes-$rideId'));
  if (f.evaluate().isEmpty) return null;
  return tester.widget<Text>(f.first).data;
}

SelectRideRouteLabels r5Labels(WidgetTester tester) {
  final labels = tester
      .widget<SelectRideRouteLabelsScope>(
        find.byType(SelectRideRouteLabelsScope),
      )
      .labels;
  expect(labels, isNotNull, reason: 'no route labels shown');
  return labels!;
}
