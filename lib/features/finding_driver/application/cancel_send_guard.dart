import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';

/// What the server says of [cancel]'s fee just before a try leaves the
/// phone: the trip is read, every time. Null: it cannot be reached, so the
/// try counts as one the server did not answer.
Future<CancelFeeCheck?> checkCancelBeforeSending(
  ApiClient api,
  PendingCancel cancel,
) async {
  // The demo server has no `cancelPreview`; an end-early is paid by the
  // distance, not by a cancel fee.
  if (!api.contractWire || cancel.command != PendingCancelCommand.cancel) {
    return CancelFeeCheck.asShown;
  }
  try {
    return cancel.feeCheck(
      tripProjectionOf(await api.get(api.tripPath(cancel.rideId))),
    );
  } on ApiError catch (error) {
    // The server has no such trip: the cancel's own answer says so.
    if (error.statusCode == 404 || error.statusCode == 410) {
      return CancelFeeCheck.asShown;
    }
    _readFailed(cancel, error);
  } catch (error) {
    _readFailed(cancel, error);
  }
  return null;
}

/// What a cancel of [rideId] costs at this moment, as the server says it;
/// null when it cannot be read or the trip does not say it.
Future<CancelPreview?> readCancelPreview(ApiClient api, String rideId) async {
  try {
    final trip = tripProjectionOf(await api.get(api.tripPath(rideId)));
    return CancelPreview.fromWire(
      trip?['cancelPreview'],
    )?.onDevice(ServerClock.toDevice);
  } catch (_) {
    return null;
  }
}

void _readFailed(PendingCancel cancel, Object error) => AppLog.warning(
  'ride.cancel.fee_read_failed',
  extra: {'rideId': cancel.rideId, 'error': error.toString()},
);

/// The cancel is not sent and not kept: [higher] leaves the question for the
/// ride's screen ([PendingCancelStore.takeAskAgain]).
Future<void> dropCancelForItsFee(
  PendingCancel cancel, {
  required bool higher,
}) async {
  AppLog.warning(
    'ride.cancel.not_sent_fee_not_shown',
    extra: {'rideId': cancel.rideId, 'higher': higher},
  );
  if (higher) await PendingCancelStore.markAskAgain(cancel.rideId);
  await PendingCancelStore.remove(cancel.rideId);
}
