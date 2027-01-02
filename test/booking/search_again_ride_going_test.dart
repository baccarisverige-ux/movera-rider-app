// Owner 2 Jan 2027, one ride at a time: "You already have a ride going. Here
// it is." The same answer on the two roads that book again after a ride ended:
// "Search again" after no driver was found, and after a no-show. The booked
// ride whose search began meanwhile opens; nothing is cancelled.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart' show useBlankMaps;

const _opened = 'You already have a ride going. Here it is.';
const _later = 'You already have a ride going. Try again in a moment.';
const _pickup = LatLng(59.3293, 18.0686);
const _drop = LatLng(59.3326, 18.0649);

/// The app's stand-in server, which refuses the new ride.
class _Refuses extends http.BaseClient {
  final inner = InProcessMockClient(searchExpiresAfter: Duration.zero);
  int books = 0;
  final cancels = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path.endsWith('/cancel')) cancels.add(path);
    if (request.method != 'POST' || path != '/api/v1/rides') {
      return inner.send(request);
    }
    books++;
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({
            'code': 'conflict',
            'message': 'You already have a ride going.',
            'requestId': 'req_test',
            'retryable': false,
            'reason': 'active_trip_exists',
          }),
        ),
      ),
      409,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}

Map<String, Object?> _going(String id, String kind, String status) => {
  'tripId': id,
  'kind': kind,
  'status': status,
  'version': 6,
  'createdAt': '2027-01-02T09:00:00Z',
  'updatedAt': '2027-01-02T09:10:00Z',
  if (kind == 'scheduled') 'scheduledAt': '2027-01-02T09:20:00Z',
  'categoryId': 'economy',
  'pickup': {'lat': 59.1954, 'lng': 17.6252, 'address': 'Södertälje C'},
  'dropoff': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Hamngatan 1'},
  'stops': <Object>[],
  'fare': {'amountMinor': 34900, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'paymentMethod': 'cash',
  if (status != 'searching') 'driver': {'driverId': 'd1', 'firstName': 'Anna'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final app = RideRestoreCoordinator.instance;
  late _Refuses server;
  late ApiClient api;
  late ValueNotifier<Widget> root;
  var n = 0;
  late String ended;
  late String going;

  setUp(() {
    n++;
    ended = 'trp_ended_$n';
    going = 'trp_booked_$n';
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    L10n.use('en');
    useBlankMaps();
    server = _Refuses();
    api = ApiClient(client: server);
    root = ValueNotifier(const Scaffold(body: Text('home')));
    app
      ..showing = RestoredSurface.home
      ..onReplaceRoot = (page) => root.value = page;
    addTearDown(
      () => app
        ..showing = RestoredSurface.home
        ..onReplaceRoot = null
        ..debugServerActiveTrip = null,
    );
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });

  /// What the server answers to "which ride is going?"; null: no answer.
  void serverNames(Map<String, Object?>? trip) {
    app.debugServerActiveTrip = ApiActiveTripRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient(
          (_) async => trip == null
              ? throw http.ClientException('no line')
              : http.Response(
                  jsonEncode(trip),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                ),
        ),
      ),
    ).fetchActive;
  }

  BookingController booking() => BookingController(
    store: BookingRepository(coordinator: BookingCoordinator(api: api)),
  );

  Future<void> open(WidgetTester t, Widget page, String name) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ValueListenableBuilder(
            valueListenable: root,
            builder: (_, page, _) => page,
          ),
        ),
      ),
    );
    unawaited(
      moveraNavigatorKey.currentState!.push(
        RideStageTransition(page, settings: RouteSettings(name: name)),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> until(WidgetTester t, bool Function() there) async {
    for (var i = 0; i < 60 && !there(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> searchAgain(WidgetTester t) async {
    final again = find.text(L10n.current.searchAgain);
    await until(t, () => again.evaluate().isNotEmpty);
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(again);
    final yes = find.byKey(const ValueKey('rebook-price-accept'));
    await until(t, () => server.books > 0 || yes.evaluate().isNotEmpty);
    if (yes.evaluate().isNotEmpty) await t.tap(yes);
    await until(t, () => server.books > 0);
    expect(server.books, 1);
  }

  /// The search of a ride now ends without a driver.
  Future<void> noDriver(WidgetTester t) async {
    server.inner.rides[ended] = {
      'id': ended,
      'status': 'findingDriver',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'searchStartedAt': DateTime.now()
          .toUtc()
          .subtract(const Duration(minutes: 4))
          .toIso8601String(),
      'categoryId': 'economy',
      'paymentMethodId': 'cash',
    };
    AppScope.instance.ride
      ..rideId = ended
      ..status = RideStatus.findingDriver
      ..authoritativeVersion = 1
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    final controller = FindingDriverController(realtime: realtime, api: api);
    await open(
      t,
      FindingDrivers(
        pickupAddress: 'Sergels torg',
        destinationAddress: 'Hamngatan 1',
        pickupPosition: _pickup,
        destinationPosition: _drop,
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'Cash',
        realtime: realtime,
        searchStartedAt: DateTime.now(),
        controller: controller,
        booking: booking(),
      ),
      AppRoutes.findingDriver,
    );
    unawaited(controller.checkServerSearchState());
    await searchAgain(t);
  }

  /// The driver reports that the rider was not there.
  Future<void> noShow(WidgetTester t) async {
    await RideSnapshotStore.save(
      RideSnapshot(
        status: RideStatus.driverAssigned,
        savedAt: DateTime.now(),
        pickupAddress: 'Sergels torg',
        destinationAddress: 'Hamngatan 1',
        pickupLat: _pickup.latitude,
        pickupLng: _pickup.longitude,
        destinationLat: _drop.latitude,
        destinationLng: _drop.longitude,
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'Cash',
        rideId: ended,
      ),
    );
    AppScope.instance.ride
      ..restoreFromBackend(RideStatus.driverAssigned, id: ended)
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    await open(
      t,
      WaitingForDriver(
        pickupAddress: 'Sergels torg',
        destinationAddress: 'Hamngatan 1',
        pickupPosition: _pickup,
        destinationPosition: _drop,
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'Cash',
        categoryId: 'economy',
        booking: booking(),
      ),
      AppRoutes.waitingForDriver,
    );
    final realtime = AppScope.instance.rideRealtime as MockRideRealtime
      ..holdAssignment();
    for (final step in [
      RideStatus.driverArriving,
      RideStatus.driverWaiting,
      RideStatus.noShow,
    ]) {
      realtime.emit(
        step,
        latitude: _pickup.latitude,
        longitude: _pickup.longitude,
      );
      await t.pump(const Duration(milliseconds: 400));
    }
    await searchAgain(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    // The demo's driver stops driving.
    (AppScope.instance.rideRealtime as MockRideRealtime).cancelRide();
    await t.pump(const Duration(seconds: 15));
  }

  for (final (road, run) in [
    ('no driver was found', noDriver),
    ('a no-show', noShow),
  ]) {
    for (final (kind, status) in [
      ('scheduled', 'searching'),
      ('scheduled', 'accepted'),
      ('scheduled', 'arrived'),
      ('live', 'in_trip'),
    ]) {
      testWidgets('Search again after $road, a $kind ride is $status: it '
          'opens and the rider reads that it is the one', (t) async {
        serverNames(_going(going, kind, status));
        await run(t);
        await until(t, () => find.text(_opened).evaluate().isNotEmpty);
        expect(find.text(_opened), findsOneWidget);
        expect(
          status == 'searching'
              ? find.byType(FindingDrivers)
              : find.byType(WaitingForDriver),
          findsOneWidget,
        );
        expect(
          find.byType(FindingDrivers).evaluate().length +
              find.byType(WaitingForDriver).evaluate().length,
          1,
          reason: 'the page of the ended ride is gone',
        );
        expect(AppScope.instance.ride.rideId, going);
        expect((await RideSnapshotStore.read())?.rideId, going);
        expect(server.cancels, isEmpty);
        await close(t);
      });
    }

    testWidgets('Search again after $road, the server cannot be asked which '
        'ride: the rider still reads why, and is Home', (t) async {
      serverNames(null);
      await run(t);
      await until(t, () => find.text(_later).evaluate().isNotEmpty);
      expect(find.text(_later), findsOneWidget);
      await until(t, () => find.text('home').evaluate().isNotEmpty);
      expect(find.byType(FindingDrivers), findsNothing);
      expect(find.byType(WaitingForDriver), findsNothing);
      expect(server.cancels, isEmpty);
      await close(t);
    });
  }
}
