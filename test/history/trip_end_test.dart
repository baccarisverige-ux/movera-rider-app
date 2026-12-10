// TRIP END (owner 2026-12-10): a past ride shows where the trip really
// finished: on the route map (the drop-off pin at the end point) and in the
// open card (the end address, else the drop-off, else "Ended early").
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/data/ride_history_repositories.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../fixtures/fake_maps_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previousPlatform;
  setUp(() {
    previousPlatform = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
  });
  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previousPlatform;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
  });

  Map<String, Object?> pathJson({Object? end, String source = 'driven'}) => {
    'source': source,
    'pickup': {'lat': 59.341, 'lng': 18.05},
    'dropoff': {'lat': 59.36, 'lng': 18.0},
    'points': [
      {'lat': 59.341, 'lng': 18.05},
      {'lat': 59.344, 'lng': 18.04},
      {'lat': 59.348, 'lng': 18.032},
    ],
    'end': ?end,
  };

  test('TripPath reads the optional end; without it, none', () {
    final withEnd = TripPath.fromJson(
      pathJson(end: {'lat': 59.348, 'lng': 18.032}),
    )!;
    expect(withEnd.end!.latitude, 59.348);
    expect(withEnd.end!.longitude, 18.032);
    expect(TripPath.fromJson(pathJson())!.end, isNull);
    expect(TripPath.fromJson(pathJson(end: 'x'))!.end, isNull);
  });

  const pickup = ReservationPlace(label: 'Odenplan', lat: 59.341, lng: 18.05);
  const destination = ReservationPlace(
    label: 'Solna centrum',
    lat: 59.36,
    lng: 18.0,
  );

  Future<LatLng> dropoffPin(WidgetTester t, TripPath path) async {
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PastRideRouteMap(
            tripId: 'trip_end',
            pickup: pickup,
            destination: destination,
            loader: (_) async => path,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final map = t.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    return map.markers!
        .singleWhere((m) => m.markerId.value == 'destination')
        .position;
  }

  testWidgets('the drop-off pin is where the trip really ended (the end)', (
    t,
  ) async {
    final pin = await dropoffPin(
      t,
      TripPath.fromJson(pathJson(end: {'lat': 59.35, 'lng': 18.02}))!,
    );
    expect(pin, const LatLng(59.35, 18.02));
  });

  testWidgets('no end: a driven line ends the trip at its last point', (
    t,
  ) async {
    final pin = await dropoffPin(t, TripPath.fromJson(pathJson())!);
    expect(pin, const LatLng(59.348, 18.032));
  });

  testWidgets('no end, a planned line: the requested drop-off', (t) async {
    final pin = await dropoffPin(
      t,
      TripPath.fromJson(pathJson(source: 'planned'))!,
    );
    expect(pin, const LatLng(59.36, 18.0));
  });

  Future<List<Reservation>> history(Map<String, Object?> trip) =>
      ApiRideHistoryRepository(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'trips': [trip],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      ).loadOnDemand();

  Map<String, Object?> trip({Object? endLocation}) => {
    'tripId': 'trip_end',
    'status': 'completed',
    'fare': {'amountMinor': 25900, 'currency': 'SEK'},
    'pickup': {'address': 'Odenplan', 'lat': 59.341, 'lng': 18.05},
    'destination': {'address': 'Solna centrum', 'lat': 59.36, 'lng': 18.0},
    'endedAt': '2026-12-10T09:00:00Z',
    'endLocation': ?endLocation,
  };

  test(
    'History keeps the server\'s endLocation as the ride\'s end place',
    () async {
      final rides = await history(
        trip(
          endLocation: {
            'lat': 59.35,
            'lng': 18.02,
            'address': 'Sankt Eriksplan',
          },
        ),
      );
      final end = rides.single.endPlace!;
      expect(end.label, 'Sankt Eriksplan');
      expect(end.lat, 59.35);
      expect(end.lng, 18.02);
      final noAddress = await history(
        trip(endLocation: {'lat': 59.35, 'lng': 18.02}),
      );
      expect(noAddress.single.endPlace!.label, '');
      expect((await history(trip())).single.endPlace, isNull);
      // Kept on the device as it came.
      final stored = Reservation.tryParse(rides.single.toJson())!;
      expect(stored.endPlace!.label, 'Sankt Eriksplan');
      expect(stored.endPlace!.lat, 59.35);
    },
  );

  Reservation ride({
    ReservationPlace? end,
    bool endedEarly = false,
    ReservationStatus status = ReservationStatus.completed,
  }) => Reservation(
    reservationId: 'ondemand-trip_end',
    createdAt: DateTime(2026, 12, 10, 8),
    scheduledPickupAt: DateTime(2026, 12, 10, 9),
    pickup: pickup,
    destination: destination,
    categoryId: 'economy',
    categoryName: 'Movera',
    categoryImage: 'assets/images/rides/movera.webp',
    price: 259,
    paymentMethod: 'Apple Pay',
    status: status,
    endedEarly: endedEarly,
    endPlace: end,
  );

  Future<String> finishedLine(WidgetTester t, Reservation r) async {
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExpandableRideCard(
              ride: r,
              expanded: true,
              onToggle: () {},
              onRebook: () {},
              onGetHelp: () {},
              pathLoader: (_) async => null,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return t
        .widget<Text>(find.byKey(const ValueKey('ride-card-finished')))
        .data!;
  }

  testWidgets('the open card says where the trip finished: the end address', (
    t,
  ) async {
    final line = await finishedLine(
      t,
      ride(
        end: const ReservationPlace(
          label: 'Sankt Eriksplan',
          lat: 59.35,
          lng: 18.02,
        ),
        endedEarly: true,
      ),
    );
    expect(line, 'Finished at Sankt Eriksplan');
  });

  testWidgets('no end address: the drop-off (a trip that was not ended '
      'early)', (t) async {
    expect(await finishedLine(t, ride()), 'Finished at Solna centrum');
  });

  testWidgets('ended early with no end address: "Ended early", never an '
      'invented address', (t) async {
    final line = await finishedLine(
      t,
      ride(
        end: const ReservationPlace(label: '', lat: 59.35, lng: 18.02),
        endedEarly: true,
      ),
    );
    expect(line, 'Ended early');
    expect(
      find.textContaining('Solna centrum').evaluate().length,
      1,
      reason: 'only in the route line, not as where it finished',
    );
  });

  testWidgets('a cancelled ride shows no "finished" line (never driven to '
      'an end)', (t) async {
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExpandableRideCard(
              ride: ride(status: ReservationStatus.cancelled),
              expanded: true,
              onToggle: () {},
              onRebook: () {},
              onGetHelp: () {},
              pathLoader: (_) async => null,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ride-card-finished')), findsNothing);
  });
}
