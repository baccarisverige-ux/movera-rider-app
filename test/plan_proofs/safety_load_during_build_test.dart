import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Feed extends RideRealtime {
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => const Stream.empty();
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
  void dispose() {}
}

/// Accept, cancel and a second accept in one replay open a second trip
/// screen while the first one is still there. Its initState loads the
/// safety settings, and the first screen's safety and share buttons listen.
void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    SafetyController.resetShared();
    addTearDown(SafetyController.resetShared);
  });

  Widget trip(String driver) => WaitingForDriver(
    pickupAddress: 'P',
    destinationAddress: 'D',
    pickupPosition: const LatLng(59.33, 18.07),
    destinationPosition: const LatLng(59.34, 18.06),
    rideType: 'Movera',
    price: 259,
    paymentMethod: 'Apple Pay',
    driver: MatchedDriver(id: driver, firstName: driver),
    realtime: _Feed(),
  );

  testWidgets('a second trip screen over the first: no setState during build', (
    tester,
  ) async {
    AppScope.instance.ride.restoreFromBackend(
      RideStatus.driverAssigned,
      id: 'trp_1',
    );
    await tester.pumpWidget(MaterialApp(home: trip('a')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => trip('b')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a listener on screen sees loading start and end', (
    tester,
  ) async {
    final safety = SafetyController.shared;
    final seen = <bool>[];
    safety.addListener(() => seen.add(safety.loading));
    await tester.runAsync(() async {
      final done = safety.load();
      expect(safety.loading, isTrue);
      await done;
    });
    expect(seen, [true, false]);
  });

  testWidgets('signed out right after load: no late call', (tester) async {
    await tester.runAsync(() async {
      final done = SafetyController.shared.load();
      SafetyController.resetShared();
      await done;
    });
    expect(tester.takeException(), isNull);
  });
}
