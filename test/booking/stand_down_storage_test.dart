import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2 Jan 2027: the app never cancels a ride by itself. A ride made while
/// another ride's page stands lives on, with or without storage for the
/// outbox (rider-r5-32), and with or without a line.
class _ServerNames implements ActiveTripRepository {
  const _ServerNames(this.trip);
  final RideSnapshot? trip;

  @override
  Future<RideSnapshot?> fetchActive() async => trip;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'storage that throws: the booking does not fail, no cancel is sent',
    () async {
      // Storage that throws on every outbox read and write.
      SharedPreferences.setMockInitialValues({'movera_pending_cancels': 'x'});
      RideSnapshotStore.epoch = 0;
      var cancels = 0;
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/cancel')) cancels++;
          return http.Response(jsonEncode({'code': 'OK', 'vehicles': []}), 200);
        }),
      );
      final owner = FindingDriverController(
        realtime: MockRideRealtime(assignAfter: const Duration(days: 1)),
        ride: RideSession()..rideId = 'ride_owner',
        store: FindingDriverRepository(),
        api: api,
        delayedAfter: Duration.zero,
      );
      owner.start(
        snapshot: RideSnapshot(
          status: RideStatus.findingDriver,
          savedAt: DateTime.now(),
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupLat: 59.33,
          pickupLng: 18.06,
          destinationLat: 59.34,
          destinationLng: 18.07,
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Apple Pay',
          rideId: 'ride_owner',
        ),
        onTick: (_) {},
        onMatched: () {},
      );
      FindingDriverController.active = owner;
      addTearDown(() {
        FindingDriverController.active = null;
        owner.dispose();
      });

      final kept = await BookingCoordinator(
        api: api,
        activeTrips: _ServerNames(owner.ownershipSnapshot),
      ).reconcileCreatedFinding('ride_duplicate');

      expect(kept, 'ride_owner');
      expect(cancels, 0);
    },
  );

  group('a driver has the ride made, its cancel has a fee', () {
    final sent = <({String key, String body})>[];
    late bool online;
    late ApiClient api;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      RideSnapshotStore.epoch = 0;
      sent.clear();
      online = false;
      // A driver has it and a cancel has a fee.
      final trip = {
        'tripId': 'ride_duplicate',
        'kind': 'live',
        'status': 'accepted',
        'version': 7,
        'cancelPreview': {
          'feeNow': {'amountMinor': 5000, 'currency': 'SEK'},
          'kind': 'cancel',
        },
      };
      api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/ride_duplicate/cancel')) {
            sent.add((
              key: request.headers['Idempotency-Key']!,
              body: request.body,
            ));
            if (!online) throw http.ClientException('no line');
            return http.Response(
              jsonEncode({...trip, 'status': 'cancelled_by_rider'}),
              200,
            );
          }
          return http.Response(
            jsonEncode(
              request.url.path.endsWith('/ride_duplicate') ? trip : {},
            ),
            200,
          );
        }),
      );
      AppScope.instance.ride
        ..rideId = 'ride_duplicate'
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..observeProjection(trip);
      final owner = FindingDriverController(
        realtime: MockRideRealtime(assignAfter: const Duration(days: 1)),
        ride: RideSession()..rideId = 'ride_owner',
        store: FindingDriverRepository(),
        api: api,
        delayedAfter: Duration.zero,
      );
      owner.start(
        snapshot: RideSnapshot(
          status: RideStatus.findingDriver,
          savedAt: DateTime.now(),
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupLat: 59.33,
          pickupLng: 18.06,
          destinationLat: 59.34,
          destinationLng: 18.07,
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'Cash',
          rideId: 'ride_owner',
        ),
        onTick: (_) {},
        onMatched: () {},
      );
      FindingDriverController.active = owner;
      addTearDown(() {
        FindingDriverController.active = null;
        owner.dispose();
      });
      final kept = await BookingCoordinator(
        api: api,
        activeTrips: _ServerNames(owner.ownershipSnapshot),
      ).reconcileCreatedFinding('ride_duplicate');
      expect(kept, 'ride_owner');
    });

    test('no cancel is sent and none is kept', () async {
      expect(sent, isEmpty);
      expect(await PendingCancelStore.find('ride_duplicate'), isNull);
      expect(await PendingCancelStore.all(), isEmpty);
    });

    test('the line is back: still none goes out, nobody is asked', () async {
      online = true;
      final results = await FindingDriverController.flushPendingCancels(
        api: api,
      );
      expect(results, isEmpty);
      expect(sent, isEmpty);
      expect(await PendingCancelStore.takeAskAgain('ride_duplicate'), isFalse);
    });

    test('the rider cancels it on its own page: that one is sent, and names '
        'the fee', () async {
      final own = await PendingCancelStore.enqueue(
        rideId: 'ride_duplicate',
        expectedVersion: 7,
        feeShown: const Money(5000),
      );
      expect(own.body()['shownFee'], {'amountMinor': 5000, 'currency': 'SEK'});
      online = true;
      final results = await FindingDriverController.flushPendingCancels(
        api: api,
      );
      expect(results['ride_duplicate'], PendingCancelResult.sent);
      expect(sent.single.key, own.idempotencyKey);
      expect(jsonDecode(sent.single.body)['shownFee'], {
        'amountMinor': 5000,
        'currency': 'SEK',
      });
    });
  });
}
