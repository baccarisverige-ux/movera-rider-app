import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// Decision 274: the ride the rider switched "Share my location" on for, so
/// sharing comes back when the app does (another app, a locked phone, killed
/// and opened again). Only the choice: a ride id, NEVER a position. Another
/// ride's id never counts. It goes when he switches it off, gets in, or the
/// ride ends, and with the sign-out ([key] is a `movera_` key).
abstract final class ShareLocationMemory {
  static const key = 'movera_share_location_trip';

  /// The ride it was switched on for; null: none.
  static Future<String?> tripId() async {
    try {
      return (await PreferencesStore.load()).getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> remember(String tripId) =>
      _write((prefs) => prefs.setString(key, tripId));

  static Future<void> forget() => _write((prefs) => prefs.remove(key));

  static Future<void> _write(
    Future<void> Function(PreferencesStore prefs) change,
  ) async {
    try {
      await change(await PreferencesStore.load());
    } catch (error) {
      AppLog.warning(
        'ride.share_location.memory_failed',
        extra: {'error': error.toString()},
      );
    }
  }
}
