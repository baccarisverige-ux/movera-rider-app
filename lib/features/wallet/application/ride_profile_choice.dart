import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// Owner (approved 2026-12-10: wallet-payments-personal-business.png,
/// choose-ride-C-business-selected.png): the Personal / Business choice is
/// ONE value, shared by Wallet & Payments and Choose a ride (the key
/// [WalletStore.saveBusiness] writes).
abstract final class RideProfileChoice {
  static const key = 'movera_payment_business';

  /// The choice that is being written now, or could not be written: what the
  /// rider sees. An order reads it ([RideProfileWire]), so it never goes out
  /// with the profile before a switch.
  static bool? _writing;

  static Future<bool> load() async {
    final writing = _writing;
    if (writing != null) return writing;
    final prefs = await PreferencesStore.load();
    return _writing ?? prefs.getBool(key) ?? false;
  }

  static Future<void> save(bool business) async {
    _writing = business;
    _writes++;
    final write = _writes;
    try {
      final prefs = await PreferencesStore.load();
      // A newer choice is written by its own call.
      if (write != _writes) return;
      await prefs.setBool(key, business);
    } catch (error) {
      AppLog.warning(
        'payments.profile_choice_write_failed',
        extra: {'error': '$error'},
      );
      rethrow;
    }
    if (write == _writes) _writing = null;
  }

  static int _writes = 0;

  /// Sign-out: nothing of the last rider stays (user_data_wipe.dart).
  static void forget() {
    _writes++;
    _writing = null;
  }

  @visibleForTesting
  static bool? get writing => _writing;
}
