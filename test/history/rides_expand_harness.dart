// RIDES-EXPAND (owner mockup 2026-12-10): rides and a pump for Activity >
// Rides with expandable cards (not a test).
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';

/// Odenplan -> Arlanda Terminal 5 along the E4, about 37 km.
const arlandaRoute = [
  GeoPoint(59.3430, 18.0490),
  GeoPoint(59.3530, 18.0340),
  GeoPoint(59.3700, 18.0050),
  GeoPoint(59.4100, 17.9650),
  GeoPoint(59.4700, 17.9400),
  GeoPoint(59.5300, 17.9300),
  GeoPoint(59.5900, 17.9250),
  GeoPoint(59.6300, 17.9300),
  GeoPoint(59.6519, 17.9186),
];

const solnaRoute = [
  GeoPoint(59.3146, 18.0727),
  GeoPoint(59.3240, 18.0640),
  GeoPoint(59.3340, 18.0450),
  GeoPoint(59.3450, 18.0250),
  GeoPoint(59.3590, 18.0000),
];

const liljeholmenRoute = [
  GeoPoint(59.3470, 18.0730),
  GeoPoint(59.3380, 18.0580),
  GeoPoint(59.3250, 18.0420),
  GeoPoint(59.3100, 18.0230),
];

const gamlaStanRoute = [
  GeoPoint(59.3430, 18.0490),
  GeoPoint(59.3340, 18.0600),
  GeoPoint(59.3250, 18.0710),
];

Reservation pastRide({
  required String id,
  required String category,
  required String name,
  required List<GeoPoint> route,
  required String from,
  required String to,
  required DateTime at,
  required double price,
  ReservationStatus status = ReservationStatus.completed,
  String payment = 'Apple Pay',
  String? reason,
}) => Reservation(
  reservationId: 'ondemand-$id',
  createdAt: at.subtract(const Duration(minutes: 30)),
  scheduledPickupAt: at,
  pickup: ReservationPlace(
    label: from,
    lat: route.first.latitude,
    lng: route.first.longitude,
  ),
  destination: ReservationPlace(
    label: to,
    lat: route.last.latitude,
    lng: route.last.longitude,
  ),
  categoryId: category,
  categoryName: name,
  categoryImage: 'assets/images/rides/movera.webp',
  price: price,
  paymentMethod: payment,
  status: status,
  cancellationReason: reason,
);

final completedRides = [
  pastRide(
    id: 'trip_arlanda',
    category: 'comfort',
    name: 'Comfort',
    route: arlandaRoute,
    from: 'Odenplan, 113 22 Stockholm',
    to: 'Stockholm Arlanda Airport, Terminal 5',
    at: DateTime(2026, 12, 8, 6, 40),
    price: 589,
  ),
  pastRide(
    id: 'trip_solna',
    category: 'economy',
    name: 'Movera',
    route: solnaRoute,
    from: 'Medborgarplatsen, 118 72 Stockholm',
    to: 'Solna centrum, 171 45 Solna',
    at: DateTime(2026, 12, 5, 18, 12),
    price: 219,
    payment: 'Visa •••• 4242',
  ),
  pastRide(
    id: 'trip_lilje',
    category: 'xl',
    name: 'Movera XL',
    route: liljeholmenRoute,
    from: 'Valhallavägen 79, 114 28 Stockholm',
    to: 'Liljeholmstorget 7, 117 63 Stockholm',
    at: DateTime(2026, 12, 1, 9, 5),
    price: 312,
  ),
];

final cancelledRides = [
  pastRide(
    id: 'trip_gamla',
    category: 'economy',
    name: 'Movera',
    route: gamlaStanRoute,
    from: 'Odenplan, 113 22 Stockholm',
    to: 'Stortorget, 111 29 Stockholm',
    at: DateTime(2026, 12, 7, 21, 30),
    price: 149,
    status: ReservationStatus.cancelled,
    reason: 'Changed my mind',
  ),
  pastRide(
    id: 'trip_kth',
    category: 'comfort',
    name: 'Comfort',
    route: liljeholmenRoute,
    from: 'Valhallavägen 79, 114 28 Stockholm',
    to: 'Liljeholmstorget 7, 117 63 Stockholm',
    at: DateTime(2026, 11, 29, 8, 15),
    price: 268,
    status: ReservationStatus.cancelled,
    reason: 'Driver took too long',
  ),
];

final _routes = {
  'trip_arlanda': arlandaRoute,
  'trip_solna': solnaRoute,
  'trip_lilje': liljeholmenRoute,
  'trip_gamla': gamlaStanRoute,
  'trip_kth': liljeholmenRoute,
};

Future<TripPath?> sketchPath(String tripId) async {
  final route = _routes[tripId];
  if (route == null) return null;
  return TripPath(
    source: tripId == 'trip_gamla' || tripId == 'trip_kth'
        ? TripPathSource.planned
        : TripPathSource.driven,
    points: route,
    pickup: route.first,
    dropoff: route.last,
  );
}

/// The trip's length and time as the owner's mockup reads them.
Future<RideRouteSummary?> sketchSummary(String tripId) async =>
    switch (tripId) {
      'trip_arlanda' => const RideRouteSummary(meters: 36800, seconds: 2040),
      'trip_solna' => const RideRouteSummary(meters: 6400, seconds: 960),
      'trip_lilje' => const RideRouteSummary(meters: 7900, seconds: 1260),
      'trip_gamla' => const RideRouteSummary(meters: 2600, seconds: 540),
      'trip_kth' => const RideRouteSummary(meters: 7900, seconds: 1260),
      _ => null,
    };

/// Activity > Rides on Home's tab layer at 402 x 874, expandable cards on.
Future<void> pumpExpandRides(
  WidgetTester t, {
  required int tab,
  ValueChanged<Reservation>? onRebook,
  Key? boundary,
}) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final layerTab = ValueNotifier<int>(HomeTabs.home);
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Stack(
            children: [
              HomeTabLayer(
                tab: layerTab,
                onSelect: (_) {},
                pageFor: (_) => RideHistory(
                  reservations: ReservationController(
                    store: LocalReservationRepository(
                      storage: MemoryReservationStorage(),
                    ),
                  ),
                  onDemandReader: () async => [
                    ...completedRides,
                    ...cancelledRides,
                  ],
                  receiptLoader: (_) async => null,
                  pathLoader: sketchPath,
                  summaryLoader: sketchSummary,
                  initialTab: tab,
                  showBackButton: false,
                  expandableCards: true,
                  onRebook: onRebook,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  layerTab.value = HomeTabs.activity;
  await t.pumpAndSettle();
}
