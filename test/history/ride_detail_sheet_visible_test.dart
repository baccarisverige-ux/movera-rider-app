import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// RIDE-DETAILS (owner, iPhone, TestFlight 96-98): Activity -> Rides ->
/// Completed / Cancelled -> tap a ride showed the route map only; the trip
/// details were there for about a second (while the path loaded) and then
/// gone.
///
/// Cause: every MoveraSheet sat on a PointerInterceptor, which on iOS is a
/// native view under the whole sheet. Once the path loaded, the Google map
/// (a second native view) opened inside it, and iOS lost the Flutter rows
/// painted after the map. The past-ride sheet no longer puts a native
/// view under its map (web keeps the interceptor, where it is needed).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previousPlatform;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

  Reservation ride(ReservationStatus status) => Reservation(
    reservationId: 'ondemand-trip_rd1',
    createdAt: DateTime(2026, 11, 1, 9),
    scheduledPickupAt: DateTime(2026, 11, 1, 9, 20),
    pickup: const ReservationPlace(label: 'Odenplan', lat: 59.343, lng: 18.049),
    destination: const ReservationPlace(
      label: 'Solna centrum',
      lat: 59.359,
      lng: 18.0,
    ),
    categoryId: 'economy',
    categoryName: 'Movera',
    categoryImage: 'assets/images/rides/movera.webp',
    price: 259,
    paymentMethod: 'Apple Pay',
    status: status,
    cancellationReason: status.isCompleted ? null : 'Changed my mind',
  );

  Future<void> openFromActivity(
    WidgetTester t,
    ReservationStatus status,
  ) async {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tab = ValueNotifier<int>(HomeTabs.home);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Stack(
            children: [
              HomeTabLayer(
                tab: tab,
                onSelect: (_) {},
                pageFor: (_) => RideHistory(
                  reservations: ReservationController(
                    store: LocalReservationRepository(
                      storage: MemoryReservationStorage(),
                    ),
                  ),
                  onDemandReader: () async => [ride(status)],
                  receiptLoader: (_) async => const ServerReceipt(
                    total: Money(25900, 'SEK'),
                    paymentMethod: 'apple_pay',
                  ),
                  // The path arrives a moment after the sheet opens, as live.
                  pathLoader: (_) => Future.delayed(
                    const Duration(milliseconds: 900),
                    () => const TripPath(
                      source: TripPathSource.driven,
                      points: [
                        GeoPoint(59.343, 18.049),
                        GeoPoint(59.350, 18.030),
                        GeoPoint(59.359, 18.0),
                      ],
                      pickup: GeoPoint(59.343, 18.049),
                      dropoff: GeoPoint(59.359, 18.0),
                    ),
                  ),
                  initialTab: status.isCompleted ? 1 : 2,
                  showBackButton: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    tab.value = HomeTabs.activity;
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Solna centrum').first);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
  }

  for (final status in [
    ReservationStatus.completed,
    ReservationStatus.cancelled,
  ]) {
    final title = status.isCompleted ? 'Completed ride' : 'Cancelled ride';

    testWidgets('${status.name}: the details stay on screen after the path '
        'loads and the map opens', (t) async {
      await openFromActivity(t, status);
      expect(find.text(title), findsOneWidget);
      expect(find.byKey(const ValueKey('history-route-map')), findsOneWidget);
      for (final row in [
        find.byKey(const ValueKey('history-detail-price')),
        find.textContaining('Apple Pay'),
        find.byKey(const ValueKey('history-get-help')),
        if (status.isCompleted) find.byKey(const ValueKey('receipt-heading')),
        if (!status.isCompleted) find.textContaining('Changed my mind'),
      ]) {
        expect(row.hitTestable(), findsWidgets, reason: '$row');
        expect(t.getRect(row.first).bottom, lessThanOrEqualTo(874));
      }
    });

    testWidgets('${status.name}: no native pointer view sits under the '
        "sheet's map (iOS drops the rows painted after the map)", (t) async {
      await openFromActivity(t, status);
      final interceptors = find.ancestor(
        of: find.byKey(const ValueKey('history-route-map')),
        matching: find.byType(PointerInterceptor),
      );
      final intercepting = t
          .widgetList<PointerInterceptor>(interceptors)
          .where((p) => p.intercepting);
      expect(intercepting, isEmpty);
    });
  }
}
