import 'package:movera_rider/core/logging/app_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bug 2026-11-30 (owner: the popup came back): the floating upgrade popup
/// shows once per trip, also across an app restart or a rebuilt screen.
/// One key holds the trip id it was shown for; a new trip overwrites it and
/// [clear] removes it when the trip ends.
abstract final class UpgradePopupMemory {
  static const key = 'upgrade_popup_shown_trip';

  static Future<bool> shownFor(String tripId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key) == tripId;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markShown(String tripId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, tripId);
    } catch (error) {
      AppLog.warning(
        'ride.upgrade_popup.memory_failed',
        extra: {'error': error.toString()},
      );
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (error) {
      AppLog.warning(
        'ride.upgrade_popup.memory_failed',
        extra: {'error': error.toString()},
      );
    }
  }
}
