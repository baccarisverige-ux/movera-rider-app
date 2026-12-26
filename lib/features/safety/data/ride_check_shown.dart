import 'dart:convert';

import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/safety/data/ride_check_unsent.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';

/// The reports "the card is shown" Movera has not confirmed: without one its
/// no-answer clock never starts. Kept beside the checks, never as one, so no
/// card comes back and no trip shows it. The key starts with `movera_`: a
/// sign-out wipes it, as a kept SOS.
class RideCheckShownKept {
  static const prefKey = 'movera_pending_ride_check_shown_v1';

  /// The id of the report in `RideCheckResend`, next to the check's answers.
  static String idFor(String checkId) => 'shown $checkId';

  static String? checkIdOf(String id) =>
      id.startsWith('shown ') ? id.substring('shown '.length) : null;

  List<RideCheckEvent>? _kept;

  Future<List<RideCheckEvent>> read() async => _kept ??= await _load();

  Future<List<RideCheckEvent>> _load() async {
    try {
      final raw = (await PreferencesStore.load()).getString(prefKey);
      final json = raw == null ? null : jsonDecode(raw);
      return [
        if (json is List)
          for (final item in json)
            if (item is Map)
              if (RideCheckEvent.fromJson(Map<String, dynamic>.from(item))
                  case final event when RideCheckUnsent.of(event) != null)
                event,
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> add(
    String tripId,
    String checkId,
    RideCheckTrigger trigger,
    DateTime at,
  ) async => _save([
    ...await read(),
    newRideCheckUnsent(at: at).on(
      RideCheckEvent(
        eventId: checkId,
        rideId: tripId,
        type: trigger.eventType,
        at: at,
        payload: {'trigger': trigger.wire},
      ),
    ),
  ]);

  /// [unsent] on the kept report, or nothing kept any more (null).
  Future<void> update(String checkId, RideCheckUnsent? unsent) async {
    final kept = await read();
    if (!kept.any((event) => event.eventId == checkId)) return;
    await _save([
      for (final event in kept)
        if (event.eventId != checkId)
          event
        else if (unsent != null)
          unsent.on(event),
    ]);
  }

  Future<void> _save(List<RideCheckEvent> kept) async {
    _kept = kept;
    try {
      final prefs = await PreferencesStore.load();
      if (kept.isEmpty) {
        await prefs.remove(prefKey);
      } else {
        await prefs.setString(
          prefKey,
          jsonEncode([for (final event in kept) event.toJson()]),
        );
      }
    } catch (_) {
      // No storage: it is still sent again while the app is open.
    }
  }
}
