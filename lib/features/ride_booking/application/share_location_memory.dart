import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// What came of the question "Share your location".
enum ShareAnswer {
  yes,

  /// The button "Not now".
  no,

  /// Closed without a button: no answer, asked again on the next ride.
  closed,

  /// It could not be asked now, or the ride closed it: asked again soon.
  later,
}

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

  static Future<void> remember(String tripId) => _write((prefs) async {
    await prefs.setString(key, tripId);
    await prefs.remove(offKey);
  });

  /// The ride is over, or the search starts again: the "on" goes. The answer
  /// ([answerKey]) stays, and so does an "off" ([offKey]): when another
  /// driver takes the same ride it is still off for it.
  static Future<void> forget() => _write((prefs) => prefs.remove(key));

  /// Owner 2026-12-24 ("Ask user only once then it's allways on !"): the
  /// answer to "Share your location", for every ride. Gone with the sign-out:
  /// who signs in next is asked themselves.
  static const answerKey = 'movera_share_location_answer';

  /// The ride it was switched off for by hand; only that ride.
  static const offKey = 'movera_share_location_off_trip';

  /// True: yes; false: no; null: never asked. The word 'no' of build 166 also
  /// stood for a sheet that was only swiped away: it does not count, so that
  /// rider is asked once more.
  static Future<bool?> answer() async => switch (await _read(answerKey)) {
    'yes' => true,
    'not_now' => false,
    _ => null,
  };

  static Future<void> rememberAnswer(bool yes) =>
      _write((prefs) => prefs.setString(answerKey, yes ? 'yes' : 'not_now'));

  /// The ride whose question he closed without a button; the next ride asks
  /// again.
  static const askedKey = 'movera_share_location_asked_trip';

  static Future<String?> askedTripId() => _read(askedKey);

  static Future<void> rememberAsked(String tripId) =>
      _write((prefs) => prefs.setString(askedKey, tripId));

  static Future<String?> offTripId() => _read(offKey);

  static Future<void> rememberOff(String tripId) => _write((prefs) async {
    await prefs.setString(offKey, tripId);
    await prefs.remove(key);
  });

  static Future<String?> _read(String key) async {
    try {
      return (await PreferencesStore.load()).getString(key);
    } catch (_) {
      return null;
    }
  }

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
