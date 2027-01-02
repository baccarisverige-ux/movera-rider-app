// Deep check 2026-12-31 (rider app): a confirmed "Switch to Priority" while
// searching. The server really changes the ride's car and price
// (movera-server src/trips/upgrade.ts confirmUpgrade: category_id, fare_minor,
// booked_fare_minor). Asserts the SAFE behaviour: the app then shows the
// price and the car the ride really has. RED = the fault is real.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

const staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

class FeedRealtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() => c.close();
}

Map<String, Object?> sek(int m) => {'amountMinor': m, 'currency': 'SEK'};

/// The trip after the upgrade, as movera-server's tripProjection answers.
Map<String, Object?> upgradedTrip(String id) => {
  'tripId': id,
  'kind': 'on_demand',
  'status': 'matching',
  'version': 3,
  'categoryId': 'priority',
  'fare': sek(33900),
  'fareLines': [
    {'code': 'base', 'amount': sek(33900)},
  ],
  'paymentMethodId': 'cash',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
};

class UpgradeServer extends http.BaseClient {
  final calls = <String>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (request.method == 'POST' && path.endsWith('/upgrade')) {
      final id = path.split('/').reversed.elementAt(1);
      return _json(200, upgradedTrip(id));
    }
    if (request.method == 'POST' && path.endsWith('/raise-price')) {
      // The server raises the fare the trip HAS: 339 + 50.
      final id = path.split('/').reversed.elementAt(1);
      return _json(200, {
        ...upgradedTrip(id),
        'version': 4,
        'fare': sek(38900),
      });
    }
    return _json(404, {'code': 'not_found'});
  }

  static http.StreamedResponse _json(int s, Object b) => http.StreamedResponse(
    Stream.value(utf8.encode(jsonEncode(b))),
    s,
    headers: {'content-type': 'application/json'},
  );
}

RideSnapshot booked(String id) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg',
  destinationAddress: 'Medborgarplatsen',
  pickupLat: 59.3326,
  pickupLng: 18.0649,
  destinationLat: 59.3143,
  destinationLng: 18.0735,
  rideType: 'Movera',
  categoryId: 'economy',
  price: 259,
  bookedFareMinor: 25900,
  currency: 'SEK',
  paymentMethod: 'Pay in car',
  paymentMethodId: 'cash',
  rideId: id,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  });

  Future<FindingDriverController> confirmed(String id) async {
    final rt = FeedRealtime();
    addTearDown(rt.dispose);
    final c = FindingDriverController(
      realtime: rt,
      ride: RideSession()
        ..rideId = id
        ..status = RideStatus.findingDriver,
      api: ApiClient(client: UpgradeServer(), env: staging),
    );
    addTearDown(c.dispose);
    c.start(snapshot: booked(id), onTick: (_) {}, onMatched: () {});
    expect(await c.confirmUpgrade('qte_1'), isA<UpgradeConfirmed>());
    return c;
  }

  test('R1a the price while searching is the upgraded 339, not 259', () async {
    final c = await confirmed('u1');
    expect(c.currentPrice, 339);
  });

  test('R1b the saved ride holds the new car and price', () async {
    await RideSnapshotStore.save(booked('u2'));
    await confirmed('u2');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final saved = await RideSnapshotStore.read();
    // ignore: avoid_print
    print(
      'REAL saved ride: ${saved?.price}, car ${saved?.categoryId}, '
      'booked fare ${saved?.bookedFareMinor}',
    );
    expect(saved?.price, 339);
    expect(saved?.categoryId, 'priority');
  });

  test('R1d raise by 50 after the upgrade: the price the button offers is '
      'the price the server then makes', () async {
    final c = await confirmed('u4');
    final offered = c.currentPrice + 50; // PriceBumpCard: current + step
    expect(await c.confirmPriceIncreaseBy(const Money(5000, 'SEK')), isTrue);
    // ignore: avoid_print
    print('REAL button: $offered, ride after the raise: ${c.currentPrice}');
    expect(offered, c.currentPrice);
  });

  testWidgets('R1c "driver found" after the upgrade: the ride page says '
      '339 kr', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const id = 'u3';
    final rt = FeedRealtime();
    addTearDown(rt.dispose);
    addTearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);
    AppScope.instance.ride
      ..rideId = id
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..bookedPaymentMethodId = 'cash';
    final server = UpgradeServer();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
    final c = FindingDriverController(
      realtime: rt,
      api: ApiClient(client: server, env: staging),
    );
    unawaited(
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Sergels torg',
            destinationAddress: 'Medborgarplatsen',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Pay in car',
            realtime: rt,
            controller: c,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(await c.confirmUpgrade('qte_1'), isA<UpgradeConfirmed>());
    await tester.pump(const Duration(seconds: 1));
    expect(server.calls, contains('POST /api/v1/trips/$id/upgrade'));
    // The driver accepts; the server's trip says the new fare again.
    rt.c.add(
      RideRealtimeEvent(
        tripId: id,
        status: RideStatus.driverAssigned,
        sequence: 5,
        driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
        payload: {
          wholeProjectionKey: true,
          ...upgradedTrip(id),
          'status': 'driver_to_pickup',
          'version': 5,
        },
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final page = tester.widget<WaitingForDriver>(find.byType(WaitingForDriver));
    // ignore: avoid_print
    print('REAL ride page: ${page.price} ${page.currency}, ${page.rideType}');
    final money = tester
        .widgetList<Text>(find.byType(Text, skipOffstage: false))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .where((t) => t.contains('259') || t.contains('339'))
        .toList();
    // ignore: avoid_print
    print('REAL amounts on screen: $money');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(page.price, 339);
  });
}
