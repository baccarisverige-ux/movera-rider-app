// The live event hands on what the trip says about its price and its car
// class; the one reader of it, and the server's trip a reopen adopts.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/data/trip_price.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'trip_price_world.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
  });

  testWidgets('a live event carries the class, the lines, the quote and the '
      'wallet part of the trip', (tester) async {
    final trip = serverTrip(
      'live',
      version: 4,
      fare: 41900,
      raised: 5000,
      waiting: 3000,
      off: 2000,
      wallet: 1000,
      credit: 2000,
      cash: 38900,
      category: 'priority',
      status: 'arrived',
    );
    final feed = ApiRideRealtime(
      api: ApiClient(
        env: staging,
        client: MockClient((request) async {
          final own = request.url.path.endsWith('/trips/live');
          return http.Response(
            jsonEncode(own ? trip : {'code': 'not_found'}),
            own ? 200 : 404,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
      connection: RealtimeConnection(),
    );
    final events = <RideRealtimeEvent>[];
    final sub = feed.subscribe('live').listen(events.add);
    for (var i = 0; i < 10 && events.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    unawaited(sub.cancel());
    feed.dispose();
    await tester.pump(const Duration(seconds: 30));
    final price = TripPrice.ofEvent(events.first)!;
    expect(price.version, 4);
    expect(price.fare, const Money(41900, 'SEK'));
    expect(price.categoryId, 'priority');
    expect(price.holdsWaiting, isTrue);
    expect(price.bookedFareMinor, 33900);
    expect(price.quoteId, 'qte_priority');
    expect(price.discountMinor, 2000);
    expect(price.walletMinor, 1000);
    expect(price.moveraCredit, const Money(2000, 'SEK'));
    expect(price.payInCar, const Money(38900, 'SEK'));
  });

  test('a fare in another currency is not this trip\'s price', () {
    final trip = serverTrip('x', version: 1);
    expect(TripPrice.read(trip, currency: 'EUR'), isNull);
    final ride = booked('x').copyWith(currency: 'EUR');
    expect(TripPrice.read(trip)!.onto(ride).price, ride.price);
  });

  test('a trip without fare lines leaves the discount and the wallet part '
      'as they were', () {
    final price = TripPrice.read({
      'tripId': 'y',
      'fare': sek(30000),
    }, currency: 'SEK')!;
    final ride = price.onto(
      booked('y').copyWith(moveraDiscountMinor: 700, walletAmountMinor: 900),
    );
    expect(ride.price, 300);
    expect(ride.moveraDiscountMinor, 700);
    expect(ride.walletAmountMinor, 900);
    expect(ride.categoryId, 'economy');
  });

  test('two changes of the saved ride at once: both stay', () async {
    await RideSnapshotStore.save(booked('z'));
    await Future.wait([
      RideSnapshotStore.edit((r) => r.copyWith(arrivalAnnounced: true)),
      RideSnapshotStore.edit((r) => r.copyWith(price: 300)),
    ]);
    final saved = (await RideSnapshotStore.read())!;
    expect(saved.arrivalAnnounced, isTrue);
    expect(saved.price, 300);
  });

  test('a cleared ride is not brought back by a change of it', () async {
    await RideSnapshotStore.save(booked('q'));
    final change = RideSnapshotStore.edit((r) => r.copyWith(price: 300));
    await RideSnapshotStore.clear();
    await change;
    expect(await RideSnapshotStore.read(), isNull);
  });

  for (final (name, seen, expected) in [
    ('the price this phone last showed stays', true, 319.0),
    ('a phone that never showed one takes the fare', false, 349.0),
  ]) {
    test('the saved ride went stale, the server\'s trip has corrected '
        'waiting in its fare: $name', () async {
      if (seen) {
        await RideSnapshotStore.save(
          booked('s').copyWith(
            price: 319,
            savedAt: DateTime.now().subtract(const Duration(hours: 1)),
          ),
        );
      }
      final trip = RideProjection.toSnapshot(
        serverTrip(
          's',
          version: 7,
          fare: 34900,
          waiting: 3000,
          status: 'arrived',
        ),
      )!;
      final adopted = await RideRestoreCoordinator(
        serverActiveTrip: () async => trip,
        pendingCancel: (_) async => null,
      ).adoptServerActiveTrip();
      expect(adopted!.status, RideStatus.driverWaiting);
      expect(adopted.price, expected);
    });
  }
}
