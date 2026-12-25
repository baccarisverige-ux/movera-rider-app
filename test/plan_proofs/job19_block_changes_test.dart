import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/lifecycle/app_lifecycle.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/account_status/application/blocked_ride_watch.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'job19_blocked_server.dart';
import 'job19_support_server.dart';

/// Plan job 19, R-contract: what changes while the rider is blocked. The
/// server refuses a ride's calls once that ride has ended, and answers as
/// before once the block has ended (contract 0.18.231 limitedSession).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const refusal = ApiError(
    code: 'forbidden',
    message: 'Suspended',
    statusCode: 403,
    reason: 'account_suspended',
    projection: {'level': 'banned'},
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance;
    RiderModeration.current.value = RiderModeration.none;
  });
  tearDown(() {
    RideSnapshotStore.rideLive.value = false;
    RiderModeration.current.value = RiderModeration.none;
    BlockedRideWatch.debugRead = null;
  });

  RideSnapshot trip() => RideSnapshot(
    status: RideStatus.tripInProgress,
    savedAt: DateTime.now(),
    pickupAddress: 'A',
    destinationAddress: 'B',
    pickupLat: 59.3293,
    pickupLng: 18.0686,
    destinationLat: 59.3326,
    destinationLng: 18.0649,
    rideType: 'Movera',
    price: 259,
    paymentMethod: 'Cash',
    rideId: 't1',
  );

  test('the end of the ride was missed: its refused read ends it here', () {
    fakeAsync((async) {
      final ride = RideSession(rideId: 't1')
        ..restoreFromBackend(RideStatus.tripInProgress, id: 't1');
      RideSnapshotStore.rideLive.value = true;
      RiderModeration.onRefused(refusal);
      var over = false;
      var reads = 0;
      BlockedRideWatch.debugRead = () async {
        reads++;
        return over ? null : trip();
      };
      final watch = BlockedRideWatch(ride: ride, open: () async {})..start();
      async.elapse(const Duration(minutes: 1));
      expect(watch.value, RideGoing.yes);
      over = true;
      RiderModeration.onRefused(refusal);
      async.elapse(const Duration(seconds: 5));
      expect(watch.value, RideGoing.no);
      final before = reads;
      RiderModeration.onRefused(refusal);
      async.elapse(const Duration(minutes: 5));
      expect(reads, before, reason: 'no loop');
      watch.dispose();
    });
  });

  // Contract 0.18.235: a blocked rider's read answers the ride that is going,
  // or 204; also with only a booked ride whose driver is not on the way.
  for (final (answer, going) in [
    (http.Response('', 204), RideGoing.no),
    (
      http.Response(
        jsonEncode({
          'tripId': 't1',
          'kind': 'live',
          'status': 'in_trip',
          'version': 3,
          'pickup': {'lat': 59.3293, 'lng': 18.0686, 'address': 'A'},
          'dropoff': {'lat': 59.3326, 'lng': 18.0649, 'address': 'B'},
          'categoryId': 'movera',
          'fare': {'amountMinor': 25900, 'currency': 'SEK'},
          'createdAt': '2026-12-22T10:00:00Z',
          'updatedAt': '2026-12-22T10:00:00Z',
        }),
        200,
      ),
      RideGoing.yes,
    ),
  ]) {
    test('blocked, the active ride read answers ${answer.statusCode}', () {
      fakeAsync((async) {
        final reads = <String>[];
        final server = SupportServer()
          ..guard = (request) {
            reads.add(request.url.path);
            return answer;
          };
        RiderModeration.onRefused(refusal);
        BlockedRideWatch.debugRead = ApiActiveTripRepository(
          api: server.api,
        ).fetchActive;
        final watch = BlockedRideWatch(ride: RideSession(), open: () async {})
          ..start();
        async.elapse(const Duration(seconds: 2));
        expect(watch.value, going);
        expect(reads, ['/api/v1/rider/trips/active']);
        watch.dispose();
      });
    });
  }

  test('sharing the position stops when the server refuses it', () {
    fakeAsync((async) {
      final server = BlockedServer();
      LiveShareStop? why;
      final sender = LiveLocationSender(
        api: server.api,
        tripId: 't1',
        every: const Duration(seconds: 10),
        position: () async => const GeoPoint(59.3, 18),
        // LOC-6c: only a place with a real width goes out.
        accuracyMeters: () => 5,
        onStopped: (reason) => why = reason,
      )..start();
      async.elapse(const Duration(minutes: 5));
      expect(server.refused, ['PUT /api/v1/trips/t1/live-location']);
      expect(why, LiveShareStop.rideOver);
      expect(sender.running, isFalse);
    });
  });

  test('back in the app while blocked: the level is read again', () {
    var reads = 0;
    final app = AppLifecycleObserver(readLevel: () async => reads++);
    app.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(reads, 0, reason: 'not blocked: as before');
    RiderModeration.onRefused(refusal);
    app.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(reads, 1);
  });
}
