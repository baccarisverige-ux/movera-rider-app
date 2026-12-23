import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/trip_calls_on.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/messages/presentation/chat_appbar.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L-CALLS-ON-REDRAW (0.18.252 inAppCalls.callsOn): a change of callsOn
/// redraws the call buttons at once, also when nothing else of the ride
/// changed (the waiting sheet's signature; the chat bar listens). A
/// command's answer without the field means "no change"; a trip read
/// without it still means on (an older server).
Map<String, Object?> _trip({Object? callsOn, String id = 'trp_c'}) => {
  'tripId': id,
  'status': 'driver_to_pickup',
  'version': 1,
  'sequence': 1,
  'updatedAt': '2026-12-23T09:00:01Z',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'driver': {'driverId': 'drv_1', 'firstName': 'Ali'},
  'callsOn': ?callsOn,
};

void main() {
  setUp(TripCallsOn.clear);
  tearDown(TripCallsOn.clear);

  group('a missing callsOn', () {
    test('in a command answer: no change', () {
      RideProjection.toSnapshot(
        Map<String, dynamic>.from(_trip(callsOn: false)),
      );
      RideSession().observeProjection({'projection': _trip()});
      expect(TripCallsOn.isOn('trp_c'), isFalse);
      RideSession().observeProjection(_trip());
      expect(TripCallsOn.isOn('trp_c'), isFalse);
      RideSession().observeProjection({'projection': _trip(callsOn: true)});
      expect(TripCallsOn.isOn('trp_c'), isTrue);
    });

    test('in a trip read: on (an older server)', () {
      RideProjection.toSnapshot(
        Map<String, dynamic>.from(_trip(callsOn: false)),
      );
      RideProjection.toSnapshot(Map<String, dynamic>.from(_trip()));
      expect(TripCallsOn.isOn('trp_c'), isTrue);
    });
  });

  testWidgets('the chat bar redraws when callsOn changes', (tester) async {
    L10n.use('en');
    final chatCall = find.byKey(const ValueKey('chat-call'));
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ChatAppBar(driverName: 'Ali', rideId: 'trp_c'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(chatCall, findsOneWidget);
    RideSession().observeProjection({'projection': _trip(callsOn: false)});
    await tester.pump();
    expect(chatCall, findsNothing);
    RideSession().observeProjection({'projection': _trip(callsOn: true)});
    await tester.pump();
    expect(chatCall, findsOneWidget);
  });

  group('the waiting screen', () {
    late InProcessMockClient server;
    setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      server = InProcessMockClient();
      RideSnapshotStore.epoch = 0;
      FindingDriverController.active = null;
      AppScope.instance.ride
        ..rideId = null
        ..suppressRestore = false
        ..restoreFromBackend(RideStatus.idle);
    });

    testWidgets('callsOn turns false with nothing else changed: the call '
        'button goes at once', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const rideId = 'trp_c';
      const driver = MatchedDriver(
        id: 'drv_1',
        firstName: 'Ali',
        vehicleMake: 'Volvo',
        vehicleModel: 'EX30',
        plate: 'ABC 123',
      );
      server.rides[rideId] = {'id': rideId, 'status': 'accepted'};
      AppScope.instance.ride.restoreFromBackend(
        RideStatus.driverAssigned,
        id: rideId,
      );
      final realtime = MockRideRealtime(assignAfter: const Duration(days: 1))
        ..primeResume(status: RideStatus.driverAssigned, driver: driver);
      await tester.pumpWidget(
        MaterialApp(
          home: WaitingForDriver(
            pickupAddress: 'Sveavägen 1',
            destinationAddress: 'Hornsgatan 2',
            pickupPosition: const LatLng(59.34, 18.05),
            destinationPosition: const LatLng(59.31, 18.04),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Apple Pay',
            rideId: rideId,
            driver: driver,
            realtime: realtime,
            controller: ActiveRideController(api: ApiClient(client: server)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final call = find.bySemanticsLabel('Call driver');
      expect(call, findsOneWidget);
      RideSession().observeProjection({'projection': _trip(callsOn: false)});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(call, findsNothing);
      realtime.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
