import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// Search limit (owner, 2026-12): the server ends a search with no driver by
/// itself, app open or closed. A rider who opens the app on such a ride sees
/// "No driver found" (or Home when the search is old), never an endless
/// search. The live transport is used, against a server that says `expired`.
class _Location extends SearchingRiderLocation {
  @override
  Future<GeoPoint?> current() async => null;
  @override
  Future<GeoPoint?> request() async => null;
}

const _id = 'trp_search_limit';

RideSnapshot _search(Duration ago) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now().subtract(ago),
  createdAt: DateTime.now().subtract(ago),
  searchStartedAt: DateTime.now().subtract(ago),
  pickupAddress: 'Sergels torg',
  destinationAddress: 'Medborgarplatsen',
  pickupLat: 59.3326,
  pickupLng: 18.0649,
  destinationLat: 59.3143,
  destinationLng: 18.0735,
  rideType: 'Movera',
  price: 217,
  paymentMethod: 'Cash',
  categoryId: 'economy',
  paymentMethodId: 'cash',
  rideId: _id,
);

Map<String, dynamic> _ended() => {
  'tripId': _id,
  'status': 'expired',
  'version': 9,
  'updatedAt': DateTime.now().toUtc().toIso8601String(),
  'categoryId': 'economy',
  'paymentMethodId': 'cash',
  'fare': {'amountMinor': 21700, 'currency': 'SEK'},
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'searchStep': {
    'id': 'step_end',
    'kind': 'no_driver_found',
    'text': 'No driver available right now. You pay nothing.',
    'at': DateTime.now().toUtc().toIso8601String(),
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previous;

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    previous = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  void resetSession() => AppScope.instance.ride
    ..rideId = null
    ..suppressRestore = false
    ..authoritativeVersion = null
    ..authoritativeUpdatedAt = null
    ..restoreFromBackend(RideStatus.idle);

  RideRestoreCoordinator restoreWith({RideSnapshot? active}) =>
      RideRestoreCoordinator(
          resync: (_) async {},
          serverActiveTrip: () async => active,
        )
        ..showing = RestoredSurface.home
        ..debugAtRoot = () => true;

  testWidgets('reopened 16 minutes later: the kept search opens, the server '
      'says it ended, "No driver found" with book again shows', (tester) async {
    resetSession();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final kept = _search(const Duration(minutes: 16));
    final restore = restoreWith();
    expect(restore.surfaceFor(kept), RestoredSurface.finding);

    var reads = 0;
    final api = ApiClient(
      client: MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/$_id')) {
          reads += 1;
          return http.Response(
            jsonEncode({'ride': _ended(), ..._ended()}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '{}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final realtime = ApiRideRealtime(api: api, followStream: false);
    addTearDown(realtime.dispose);
    final controller = FindingDriverController(realtime: realtime, api: api);
    AppScope.instance.ride.restoreFromBackend(kept.status, id: _id);
    await RideSnapshotStore.save(kept);

    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.findingDriver),
        builder: (_) => FindingDrivers(
          pickupAddress: kept.pickupAddress,
          destinationAddress: kept.destinationAddress,
          pickupPosition: const LatLng(59.3326, 18.0649),
          destinationPosition: const LatLng(59.3143, 18.0735),
          rideType: kept.rideType,
          price: kept.price,
          paymentMethod: kept.paymentMethod,
          paymentMethodId: kept.paymentMethodId,
          searchStartedAt: kept.searchStart,
          createdAt: kept.createdAt,
          realtime: realtime,
          controller: controller,
          riderLocation: _Location(),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(reads, greaterThan(0));
    expect(
      find.byKey(const ValueKey<String>('ride-terminal-state-noDriverFound')),
      findsOneWidget,
    );
    expect(controller.searchStep, isNull);
    expect(AppScope.instance.ride.status, RideStatus.noDriverFound);
    // The ended search is not kept: the next start does not open it again.
    expect(
      restore.surfaceFor(await RideSnapshotStore.read()),
      RestoredSurface.home,
    );
  });

  testWidgets('reopened after more than 20 minutes: Home, no search', (
    tester,
  ) async {
    resetSession();
    final old = _search(const Duration(minutes: 21));
    final restore = restoreWith();
    expect(restore.surfaceFor(old), RestoredSurface.home);
    expect(restore.pageFor(old), isA<Home>());
    expect(restore.showing, RestoredSurface.home);
  });

  testWidgets('a server that still names the ended ride never brings the '
      'search back', (tester) async {
    resetSession();
    final restore = restoreWith(
      active: _search(Duration.zero).copyWith(status: RideStatus.noDriverFound),
    );
    expect(await restore.adoptServerActiveTrip(), isNull);
    expect(await RideSnapshotStore.read(), isNull);
  });
}
