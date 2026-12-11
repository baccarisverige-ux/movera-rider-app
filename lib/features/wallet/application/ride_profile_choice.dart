import 'package:movera_rider/core/storage/preferences_store.dart';

/// Owner (approved 2026-12-10: wallet-payments-personal-business.png,
/// choose-ride-C-business-selected.png): the Personal / Business choice is
/// ONE value, shared by Wallet & Payments and Choose a ride (the key
/// [WalletStore.saveBusiness] writes).
abstract final class RideProfileChoice {
  static const key = 'movera_payment_business';

  static Future<bool> load() async {
    final prefs = await PreferencesStore.load();
    return prefs.getBool(key) ?? false;
  }

  static Future<void> save(bool business) async {
    final prefs = await PreferencesStore.load();
    await prefs.setBool(key, business);
  }
}
