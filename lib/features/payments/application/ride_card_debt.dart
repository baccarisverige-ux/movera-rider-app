import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// What the rider owes for earlier card rides in [currency] (GET /wallet
/// `cardDebt.total`; a disputed debt is not in it).
Future<Money?> appRideCardDebt(String currency) async {
  final wallet = AppScope.instance.walletController.forCurrency(currency);
  return wallet.available ? (await wallet.loadShown()).cardDebt?.total : null;
}

/// The unpaid card rides in the ride's [currency]; null when there are none
/// or they cannot be read (nothing ever waits on an error).
Future<Money?> rideCardDebt(
  Future<Money?> Function(String currency) read,
  String? currency,
) async {
  if (currency == null) return null;
  try {
    final debt = await read(currency);
    return debt == null || debt.amountMinor <= 0 ? null : debt;
  } catch (error) {
    AppLog.warning(
      'ride_payment_switch.card_debt_read_failed',
      extra: {'error': '$error'},
    );
    return null;
  }
}
