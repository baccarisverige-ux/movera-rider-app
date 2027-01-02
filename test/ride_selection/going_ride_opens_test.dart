// Owner 2 Jan 2027, two rides: "You already have a ride going. Here it is."
// Book is refused because a ride is going: that ride opens with that sentence,
// whatever its state, booked ahead or live. The ride is read as the server
// sends it (`GET /rider/trips/active`).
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
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sentence = 'You already have a ride going. Here it is.';

class _Refuses extends InProcessMockClient {
  int books = 0;
  Completer<void>? hold;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method.toUpperCase() == 'POST' &&
        request.url.path == '/api/v1/rides') {
      books += 1;
      await hold?.future;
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
    return super.send(request);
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
  if (!const ['requested', 'searching', 'offered'].contains(status))
    'driver': {'driverId': 'd1', 'firstName': 'Anna'},
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  var n = 0;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });

  Future<void> until(WidgetTester t, bool Function() there) async {
    for (var i = 0; i < 40 && !there(); i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  late ValueNotifier<Widget> root;

  Future<_Refuses> book(
    WidgetTester t,
    ApiActiveTripRepository active, {
    Completer<void>? hold,
  }) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final transport = _Refuses()..hold = hold;
    final api = ApiClient(client: transport);
    final selection = RideSelectionController(
      quotes: ApiQuoteRepository(api: api),
      flags: const FeatureFlags(),
    );
    addTearDown(selection.dispose);
    root = ValueNotifier(const Scaffold(body: Text('home')));
    addTearDown(root.dispose);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: ValueListenableBuilder(
            valueListenable: root,
            builder: (_, page, _) => page,
          ),
        ),
      ),
    );
    unawaited(
      moveraNavigatorKey.currentState!.push(
        RideStageTransition(
          SelectRide(
            pickupAddress: 'Stockholm Central',
            destinationAddress: 'Arlanda Airport',
            pickupPosition: const LatLng(59.3300, 18.0590),
            destinationPosition: const LatLng(59.6519, 17.9186),
            pickupAlreadyConfirmed: true,
            selection: selection,
            booking: BookingController(
              store: BookingRepository(
                coordinator: BookingCoordinator(api: api),
              ),
            ),
            activeTrips: active,
          ),
          settings: const RouteSettings(name: AppRoutes.selectRide),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 800));
    await t.tap(find.text('Select Movera'));
    await t.pump();
    await until(t, () => find.byType(SetPickupPage).evaluate().isNotEmpty);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await until(t, () => transport.books > 0);
    expect(transport.books, 1);
    return transport;
  }

  ApiActiveTripRepository serverHas(Map<String, Object?> trip) =>
      ApiActiveTripRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient(
            (r) async => http.Response(
              jsonEncode(trip),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        ),
      );

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 15));
  }

  for (final kind in ['live', 'scheduled']) {
    for (final status in [
      'requested',
      'searching',
      'offered',
      'accepted',
      'driver_to_pickup',
      'arrived',
      'rider_onboard',
      'in_trip',
      'approaching_dropoff',
    ]) {
      testWidgets('the ride going is $kind, $status: it opens, and the rider '
          'reads that it is the one', (t) async {
        final id = 'trp_going_${++n}';
        final searching = const [
          'requested',
          'searching',
          'offered',
        ].contains(status);
        final page = searching
            ? find.byType(FindingDrivers)
            : find.byType(WaitingForDriver);
        await book(t, serverHas(_going(id, kind, status)));
        await until(t, () => page.evaluate().isNotEmpty);
        expect(page, findsOneWidget);
        expect(find.text(_sentence), findsOneWidget);
        expect(AppScope.instance.ride.rideId, id);
        expect((await RideSnapshotStore.read())?.rideId, id);
        await close(t);
      });
    }
  }

  testWidgets('the booked ride came on screen by itself while Book was on its '
      'way: the refusal says that it is the one', (t) async {
    final id = 'trp_going_${++n}';
    final hold = Completer<void>();
    final active = serverHas(_going(id, 'scheduled', 'searching'));
    await book(t, active, hold: hold);
    // As the trip watch does it (RideRestoreCoordinator._showLiveRide).
    final trip = (await t.runAsync(active.fetchActive))!;
    await RideSnapshotStore.save(trip);
    moveraNavigatorKey.currentState!.popUntil((route) => route.isFirst);
    root.value = RideRestoreCoordinator.instance.pageFor(trip);
    await until(
      t,
      () =>
          find.byType(SelectRide).evaluate().isEmpty &&
          find.byType(FindingDrivers).evaluate().isNotEmpty,
    );
    expect(find.byType(SelectRide), findsNothing);
    hold.complete();
    await until(t, () => find.text(_sentence).evaluate().isNotEmpty);
    expect(find.byType(FindingDrivers), findsOneWidget);
    expect(find.text(_sentence), findsOneWidget);
    await close(t);
  });
}
