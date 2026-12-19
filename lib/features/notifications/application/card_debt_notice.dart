import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';

/// P3 (contract v0.18.228 debtWallet.notices): a card debt notice (push or
/// bell row) opens the Wallet, where the rider sees "You owe X", the ride and
/// Pay now. Returns false when nothing can be opened (Sign in is showing).
Future<bool> openWalletFromNotification() async {
  await RideRestoreCoordinator.instance.firstRootResolved;
  if (await navigationBlockedBySignIn()) return true;
  return pushPageOnce(walletAndPaymentsScreen, walletNoticeRoute);
}

/// The route name of the Wallet opened from a notice (one at a time).
const walletNoticeRoute = '/wallet';
