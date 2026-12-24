import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

late FakeMapsPlatform _maps;

/// L-RIDES-CARD-MAP-TOO-CLOSE (owner's screenshot 2026-12-23, a ride of
/// 21 December, 3,00 kr): the small map of a very short ride (the same
/// address at both ends) was zoomed in so far that it showed only one grey
/// band. The camera box has a lowest width now, about 300 m.
/// From v16_past_ride_path_test (BQ-V16 (owner driver-g11.md:6, "must be for all apps live trip or
/// history including admin"): a past ride in History shows the route the
/// car really drove, read from `GET /trips/{tripId}/path`, not the drawn
/// stand-in. An old ride shows the server's planned route and says so; an
/// unreadable path shows the pins only (never a made-up line on live);
/// the demo keeps its drawing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previousPlatform;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previousPlatform = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = _maps = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previousPlatform;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
  });

  const driven = [
    GeoPoint(59.3410, 18.0500),
    GeoPoint(59.3440, 18.0400),
    GeoPoint(59.3480, 18.0320),
    GeoPoint(59.3600, 18.0010),
  ];

  TripPath path(TripPathSource source) => TripPath(
    source: source,
    points: driven,
    pickup: driven.first,
    dropoff: driven.last,
  );

  Reservation ride({bool savedPoints = true}) => Reservation(
    reservationId: 'ondemand-trip_v16',
    createdAt: DateTime.now().subtract(const Duration(minutes: 30)),
    scheduledPickupAt: DateTime.now(),
    pickup: ReservationPlace(
      label: 'Odenplan',
      lat: savedPoints ? 59.3430 : null,
      lng: savedPoints ? 18.0490 : null,
    ),
    destination: ReservationPlace(
      label: 'Solna centrum',
      lat: savedPoints ? 59.3590 : null,
      lng: savedPoints ? 18.0000 : null,
    ),
    categoryId: 'economy',
    categoryName: 'Movera',
    categoryImage: 'assets/images/rides/movera.webp',
    price: 259,
    paymentMethod: 'Apple Pay',
    status: ReservationStatus.completed,
  );

  Future<List<String>> openPastRide(
    WidgetTester tester, {
    required Future<TripPath?> Function(String tripId) loader,
    Reservation? past,
  }) async {
    final asked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: RideHistory(
          reservations: ReservationController(
            store: LocalReservationRepository(
              storage: MemoryReservationStorage(),
            ),
          ),
          onDemandReader: () async => [past ?? ride()],
          receiptLoader: (_) async => null,
          pathLoader: (id) {
            asked.add(id);
            return loader(id);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Solna centrum').first);
    await tester.pumpAndSettle();
    expect(find.text('Completed ride'), findsOneWidget);
    return asked;
  }

  /// The box of the last camera fit, as (lat span, lng span) in degrees.
  (double, double) lastFit() {
    final fits = [
      for (final u in _maps.cameraUpdates)
        if ((u.update.toJson() as List).first == 'newLatLngBounds')
          (u.update.toJson() as List)[1] as List,
    ];
    expect(fits, isNotEmpty, reason: 'no camera fit was sent');
    final sw = fits.last[0] as List;
    final ne = fits.last[1] as List;
    return (
      (ne[0] as num).toDouble() - (sw[0] as num).toDouble(),
      (ne[1] as num).toDouble() - (sw[1] as num).toDouble(),
    );
  }

  // Same address at both ends: a few metres apart at most.
  const here = [GeoPoint(59.34300, 18.04900), GeoPoint(59.34302, 18.04903)];

  testWidgets('a ride with the same address at both ends: not zoomed into '
      'one grey band', (tester) async {
    PastRideRouteMap.debugLive = true;
    await openPastRide(
      tester,
      loader: (_) async => const TripPath(
        source: TripPathSource.driven,
        points: here,
        pickup: GeoPoint(59.34300, 18.04900),
        dropoff: GeoPoint(59.34302, 18.04903),
      ),
    );
    await tester.pumpAndSettle();
    final (lat, lng) = lastFit();
    // At least pastRideMinSpanMetres (300 m) each way: a street or two
    // around the address.
    const metresPerDegree = 111320.0;
    expect(lat * metresPerDegree, greaterThanOrEqualTo(299.9));
    expect(
      lng * metresPerDegree * math.cos(59.343 * math.pi / 180),
      greaterThanOrEqualTo(299.9),
    );
  });

  testWidgets('a normal ride keeps its own box', (tester) async {
    PastRideRouteMap.debugLive = true;
    await openPastRide(
      tester,
      loader: (_) async => path(TripPathSource.driven),
    );
    await tester.pumpAndSettle();
    final (lat, lng) = lastFit();
    expect(lat, closeTo(59.3600 - 59.3410, 1e-9));
    expect(lng, closeTo(18.0500 - 18.0010, 1e-9));
  });
}
