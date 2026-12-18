import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/vouchers/application/voucher_controller.dart';

/// Payment screens D-V: the app's voucher controller (one sheet = one
/// Idempotency-Key per code).
VoucherController appVoucherController({
  required Future<void> Function() onCredited,
}) => VoucherController(
  repository: AppScope.instance.vouchers,
  sheetId: DateTime.now().microsecondsSinceEpoch.toString(),
  onCredited: onCredited,
);

/// Payment screens D-V, Wallet & Payments: the rider's zone takes voucher
/// codes now (RiderAppConfig.vouchersEnabled). Absent, false or a config
/// that cannot be read: no "Add voucher code" row.
Future<bool> appVouchersEnabled() async {
  try {
    final zone = await currentRiderZone();
    return (await AppScope.instance.riderConfig.forZone(
      zone.id,
    )).vouchersEnabled;
  } catch (_) {
    return false;
  }
}
