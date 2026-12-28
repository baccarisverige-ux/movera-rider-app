import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../history/rides_expand_harness.dart' show completedRides;

/// Fable 1 on 168: the rides Support has read are the rider's own. The next
/// one to sign in on the phone gets none of them.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sign-out empties the rides Support knows', () async {
    await OnDemandRideHistoryStore.archive(
      RideSnapshot(
        rideId: 'mine',
        status: RideStatus.paymentFinalized,
        pickupAddress: 'Odenplan',
        destinationAddress: 'Slussen',
        rideType: 'Movera',
        price: 100,
        paymentMethod: 'Cash',
        createdAt: DateTime.now(),
        savedAt: DateTime.now(),
        pickupLat: 59.34,
        pickupLng: 18.05,
        destinationLat: 59.32,
        destinationLng: 18.07,
      ),
      terminalStatus: RideStatus.paymentFinalized,
    );
    final support = AppScope.instance.support;
    await support.loadRides();
    expect(support.knownRide('mine'), isNotNull);
    UserDataWipe.resetInMemory();
    expect(support.knownRide('mine'), isNull);
  });

  test('a list asked before the sign-out leaves nothing behind', () async {
    final trip = completedRides.first.reservationId.replaceFirst(
      'ondemand-',
      '',
    );
    late final SupportController support;
    support = SupportController(
      onDemand: () async {
        support.clearLocal();
        return completedRides;
      },
      scheduled: () => const [],
    );
    await support.loadRides();
    expect(support.knownRide(trip), isNull);
  });
}
