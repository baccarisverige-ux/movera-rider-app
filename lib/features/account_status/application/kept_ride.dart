import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';

/// What this phone still knows about a ride of this rider, for the paused /
/// blocked screen (plan job 19): the server's trip is not read there.
abstract final class KeptRide {
  /// When [rideId] ended; null: not known (yet, see [readEnd]).
  static DateTime? endOf(String rideId) =>
      LastCompletedRide.forRide(rideId)?.completedAt;

  /// The same from the copy that outlives a restart.
  static Future<DateTime?> readEnd(String rideId) async {
    final kept = await RideSnapshotStore.readForArchive();
    return kept?.rideId?.trim() == rideId ? kept?.completedAt : null;
  }

  /// Whether [rideId] is a ride of this phone.
  static Future<bool> has(String rideId) async =>
      AppScope.instance.ride.rideId?.trim() == rideId ||
      LastCompletedRide.forRide(rideId) != null ||
      (await RideSnapshotStore.readForArchive())?.rideId?.trim() == rideId;
}
