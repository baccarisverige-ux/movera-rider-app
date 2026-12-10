// RIDE-DETAILS (owner, TestFlight 96-98): the past-ride sheet from
// Activity -> Rides at 402 x 874 with the real fonts, once the trip path
// has loaded and the map is open (the moment the rows used to vanish on
// the iPhone). One completed and one cancelled ride. Written to
// real_font/ride_details/ with --update-goldens and compared otherwise.
// The map itself is the test fake (a blank box): only its frame shows.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../ride_selection/real_fonts.dart';

/// google_fonts looks for its TTFs among the app's assets (runtime fetching
/// is off in tests): hand it the real files from test/fonts under the names
/// it asks for; every other asset as the test bundle has it.
void _serveTestFontAssets() {
  const weights = {
    400: 'Regular',
    500: 'Medium',
    600: 'SemiBold',
    700: 'Bold',
    800: 'ExtraBold',
  };
  final fonts = <String, String>{};
  for (final family in const ['Inter', 'Poppins', 'Urbanist']) {
    for (final w in weights.keys) {
      final file = 'test/fonts/${family.toLowerCase()}_$w.ttf';
      if (!File(file).existsSync()) continue;
      fonts['google_fonts/$family-${weights[w]}.ttf'] = file;
    }
  }
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final key = Uri.decodeFull(utf8.decode(message!.buffer.asUint8List()));
        if (key == 'AssetManifest.bin') {
          final bytes = File(
            'build/unit_test_assets/AssetManifest.bin',
          ).readAsBytesSync();
          final manifest =
              const StandardMessageCodec().decodeMessage(
                    ByteData.sublistView(bytes),
                  )
                  as Map<Object?, Object?>;
          final all = {
            ...manifest,
            for (final f in fonts.keys)
              f: [
                {'asset': f},
              ],
          };
          return const StandardMessageCodec().encodeMessage(all);
        }
        final path = fonts[key] ?? 'build/unit_test_assets/$key';
        final file = File(path);
        if (!file.existsSync()) return null;
        return ByteData.sublistView(file.readAsBytesSync());
      });
}

void main() {
  late GoogleMapsFlutterPlatform previousPlatform;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    _serveTestFontAssets();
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

  const shot = ValueKey('ride-details-shot');

  Reservation ride(ReservationStatus status) => Reservation(
    reservationId: 'ondemand-trip_rd1',
    createdAt: DateTime(2026, 11, 1, 9),
    scheduledPickupAt: DateTime(2026, 11, 1, 9, 20),
    pickup: const ReservationPlace(
      label: 'Odenplan, 113 22 Stockholm',
      lat: 59.343,
      lng: 18.049,
    ),
    destination: const ReservationPlace(
      label: 'Solna centrum, 171 45 Solna',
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

  for (final status in [
    ReservationStatus.completed,
    ReservationStatus.cancelled,
  ]) {
    testWidgets('real-font screenshot 402x874 ride details ${status.name}', (
      t,
    ) async {
      debugDisableShadows = false;
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final tab = ValueNotifier<int>(HomeTabs.home);
      await t.pumpWidget(
        RepaintBoundary(
          key: shot,
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, __) => MaterialApp(
              debugShowCheckedModeBanner: false,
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
                      pathLoader: (_) async => const TripPath(
                        source: TripPathSource.driven,
                        points: [
                          GeoPoint(59.343, 18.049),
                          GeoPoint(59.350, 18.030),
                          GeoPoint(59.359, 18.0),
                        ],
                        pickup: GeoPoint(59.343, 18.049),
                        dropoff: GeoPoint(59.359, 18.0),
                      ),
                      initialTab: status.isCompleted ? 1 : 2,
                      showBackButton: false,
                    ),
                  ),
                ],
              ),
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
      expect(find.byKey(const ValueKey('history-route-map')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('history-detail-price')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile(
          'real_font/ride_details/ride_details_402x874_${status.name}.png',
        ),
      );
      debugDisableShadows = true;
    });
  }
}
