// Another driver takes the ride: on the real ride page the first driver's car
// leaves the map, and the new one's car stands where he is, at once.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Feed implements RideRealtime {
  final _events = StreamController<RideRealtimeEvent>.broadcast();
  @override
  bool get supportsRiderSignals => false;
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => _events.stream;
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
  void researchAfterDriverCancel() {}
  @override
  void dispose() => _events.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });

  testWidgets("the first driver's car leaves the map", (tester) async {
    final feed = _Feed();
    addTearDown(feed.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'Stockholm pickup',
          destinationAddress: 'Stockholm destination',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3326, 18.0649),
          rideType: 'Movera',
          price: 259,
          paymentMethod: 'cash',
          rideId: 'swap',
          realtime: feed,
          persistRideSnapshot: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    List<LatLng> cars() => [
      for (final m
          in tester
              .widget<CustomGoogleMap>(
                find.byKey(const ValueKey('waiting-map')),
              )
              .markers!)
        if (m.markerId.value == 'driver') m.position,
    ];
    Future<void> realTime(int ms) async {
      final start = DateTime.now();
      while (DateTime.now().difference(start) < Duration(milliseconds: ms)) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    void tell(int sequence, String id, {double? lat}) => feed._events.add(
      RideRealtimeEvent(
        tripId: 'swap',
        status: RideStatus.driverArriving,
        sequence: sequence,
        driver: MatchedDriver(id: id, firstName: id, plate: 'ABC123'),
        latitude: lat,
        longitude: lat == null ? null : 18.06,
        etaSeconds: lat == null ? null : 300,
        locationAt: lat == null ? null : DateTime.now(),
      ),
    );

    tell(1, 'ali', lat: 59.34);
    await realTime(600);
    expect(cars(), [const LatLng(59.34, 18.06)]);

    tell(2, 'berit');
    await realTime(1000);
    final none = cars();
    debugPrint('MEASURED new driver, no place yet: cars $none');

    tell(3, 'berit', lat: 59.30);
    await realTime(600);
    final first = cars();
    debugPrint('MEASURED his first place 59.3: cars $first');

    // The next driver's place comes with him: no drive across the town.
    tell(4, 'cem', lat: 59.36);
    await realTime(600);
    final third = cars();
    debugPrint('MEASURED next driver at 59.36: cars $third');

    await tester.pumpWidget(const SizedBox());
    expect(none, isEmpty);
    expect(first, [const LatLng(59.30, 18.06)]);
    expect(third, [const LatLng(59.36, 18.06)]);
  });
}
