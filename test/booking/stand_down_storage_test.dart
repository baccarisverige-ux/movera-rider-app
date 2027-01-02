import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// rider-r5-32: a duplicate-ride stand-down whose outbox cannot be stored
/// still sends the cancel and does not fail the booking.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the cancel is sent when the outbox write throws', () async {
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
    ).reconcileCreatedFinding('ride_duplicate');

    expect(kept, 'ride_owner');
    expect(cancels, 1);
  });

  group('the cancel is kept for later', () {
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
      ).reconcileCreatedFinding('ride_duplicate');
      expect(kept, 'ride_owner');
      expect(sent, isNotEmpty);
    });

    test('the same key and the same bytes as the one that was sent', () async {
      final entry = await PendingCancelStore.find('ride_duplicate');
      expect(entry!.idempotencyKey, sent.first.key);
      expect(jsonEncode(entry.body()), sent.first.body);
      expect(jsonDecode(sent.first.body), isNot(contains('shownFee')));
      expect(jsonDecode(sent.first.body)['expectedVersion'], 7);
    });

    test('the line is back: it goes out as it was, nobody is asked', () async {
      final first = sent.first;
      sent.clear();
      online = true;
      final results = await FindingDriverController.flushPendingCancels(
        api: api,
      );
      expect(results['ride_duplicate'], PendingCancelResult.sent);
      expect(sent, [first]);
      expect(await PendingCancelStore.find('ride_duplicate'), isNull);
      expect(await PendingCancelStore.takeAskAgain('ride_duplicate'), isFalse);
    });

    test('the rider cancels it on its own page: a new request that names '
        'the fee', () async {
      final own = await PendingCancelStore.enqueue(
        rideId: 'ride_duplicate',
        expectedVersion: 7,
      );
      expect(own.body()['shownFee'], {'amountMinor': 0, 'currency': 'SEK'});
      expect(own.idempotencyKey, isNot(sent.first.key));
    });
  });
}
