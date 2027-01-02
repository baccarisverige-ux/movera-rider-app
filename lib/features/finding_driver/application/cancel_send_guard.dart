import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';

/// How long a cancel waits for a read of its fee: as the cancel sheet's
/// older read (`ApiRideRealtime.readHeadingFreeCancel`). Not ended in time
/// counts as not read; it is not tried again.
const cancelFeeReadLimit = Duration(seconds: 3);

/// Whether [cancel] costs more now than the rider was shown: the trip is
/// read right before every try leaves the phone. A best try: when it cannot
/// be read, or does not say the fee, the cancel goes as it is. A cancel is
/// never made impossible.
Future<bool> cancelCostsMoreNow(ApiClient api, PendingCancel cancel) async {
  // The demo server has no `cancelPreview`; an end-early is paid by the
  // distance, not by a cancel fee.
  if (!api.contractWire || cancel.command != PendingCancelCommand.cancel) {
    return false;
  }
  try {
    final trip = await api
        .get(api.tripPath(cancel.rideId))
        .timeout(cancelFeeReadLimit);
    return cancel.feeCheck(tripProjectionOf(trip)) == CancelFeeCheck.higher;
  } catch (error) {
    AppLog.warning(
      'ride.cancel.fee_read_failed',
      extra: {'rideId': cancel.rideId, 'error': error.toString()},
    );
    return false;
  }
}

/// What a cancel of [rideId] costs at this moment, as the server says it
/// (`preview`; null when it does not), and whether the driver's heading makes
/// it free (contract v0.18.13 `headingCheck.freeCancel`). Null: not read.
Future<({CancelPreview? preview, bool? headingFree})?> readCancelCost(
  ApiClient api,
  String rideId,
) async {
  try {
    final trip = tripProjectionOf(
      await api.get(api.tripPath(rideId)).timeout(cancelFeeReadLimit),
    );
    final check = trip?['headingCheck'];
    final free = check is Map ? check['freeCancel'] : null;
    return (
      preview: CancelPreview.fromWire(
        trip?['cancelPreview'],
      )?.onDevice(ServerClock.toDevice),
      headingFree: free is bool ? free : null,
    );
  } catch (_) {
    return null;
  }
}

/// [cancel] is not sent and not kept; the question waits for the ride's
/// screen ([PendingCancelStore.takeAskAgain]).
Future<void> dropCancelToAskAgain(PendingCancel cancel) async {
  AppLog.warning(
    'ride.cancel.not_sent_fee_not_shown',
    extra: {'rideId': cancel.rideId},
  );
  await PendingCancelStore.markAskAgain(cancel.rideId);
  await PendingCancelStore.remove(cancel.rideId);
}
