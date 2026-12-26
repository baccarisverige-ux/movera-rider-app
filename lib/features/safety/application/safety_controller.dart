import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/debug/web_qa_hooks.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/ride_check_service.dart';
import 'package:movera_rider/features/safety/application/safety_audio_service.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';
import 'package:movera_rider/features/safety/domain/ride_pin.dart';
import 'package:movera_rider/features/safety/domain/safety_event.dart';
import 'package:movera_rider/features/safety/domain/safety_preferences.dart';
import 'package:movera_rider/features/safety/domain/trip_share.dart';
import 'package:movera_rider/l10n/l10n.dart';

class SafetyController extends ChangeNotifier {
  SafetyController._({
    SafetyRepository? store,
    SafetyStore? session,
    EmergencyCallService? emergency,
    SafetyAudioService? audio,
    RideCheckService? rideCheck,
  }) : _events = store ?? SafetyRepository.shared,
       _session = session ?? SafetyStore.shared,
       emergency = emergency ?? EmergencyCallService.shared,
       audio =
           audio ?? SafetyAudioService(store: session ?? SafetyStore.shared),
       rideCheck =
           rideCheck ?? RideCheckService(store: session ?? SafetyStore.shared) {
    // rider-u199: an interrupted recording ends; the Kit redraws.
    this.audio.addListener(notifyListeners);
  }

  /// False when the server keeps no Safety settings (P5-R3): the Safety
  /// screens say so instead of offering changes that cannot be saved.
  bool get serverKeepsSettings => _session.served;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    audio.removeListener(notifyListeners);
    super.dispose();
  }

  factory SafetyController({
    SafetyRepository? store,
    SafetyStore? session,
    EmergencyCallService? emergency,
    SafetyAudioService? audio,
    RideCheckService? rideCheck,
  }) {
    final injected =
        store != null ||
        session != null ||
        emergency != null ||
        audio != null ||
        rideCheck != null;
    if (!injected) return shared;
    return SafetyController._(
      store: store,
      session: session,
      emergency: emergency,
      audio: audio,
      rideCheck: rideCheck,
    );
  }

  static SafetyController? _shared;
  static SafetyController get shared => _shared ??= SafetyController._();

  /// FLOW-6: the ride is over, so a recording the rider started in the
  /// Safety Kit stops and is saved. Looks only at a controller that already
  /// exists: no recording can run without one.
  ///
  /// rider-u35: with [keepRideCheck] (the trip completed, and its summary
  /// still shows an open Ride check card with its own Stop control) a
  /// card recording for that ride keeps running; the card stops it.
  static Future<void> stopRecordingForRideEnd({
    bool keepRideCheck = false,
  }) async {
    final audio = _shared?.audio;
    final active = audio?.active;
    if (active == null) return;
    if (keepRideCheck &&
        active.deviceOnly &&
        RideCheckController.existing?.sessionFor(active.rideId) != null) {
      return;
    }
    await audio!.stopIfRecording(reason: 'ride_ended');
  }

  /// rider-u205: the ride is over, so its live trip share stops (best
  /// effort); it used to stay active for its whole 6-hour expiry. Looks
  /// only at a controller that already exists: no share starts without one.
  /// Not for a link made with showsRoute: the server ends it itself and may
  /// still show where a ride that ended early stopped.
  static Future<void> stopShareForRideEnd(String? rideId) async {
    final controller = _shared;
    if (controller == null || rideId == null || rideId.isEmpty) return;
    final share = controller._session.shareFor(rideId);
    if (share != null && share.isActive && !share.showsRoute) {
      try {
        await controller.stopShare(rideId);
      } catch (error) {
        AppLog.warning(
          'safety.share.stop_failed',
          extra: {'rideId': rideId, 'error': '$error'},
        );
      }
    }
    await dropShareForRideEnd(rideId);
  }

  /// Share my trip: the link is on the phone only while the trip is live.
  /// When the trip ends (drop-off, a cancel, any other end) the share kept
  /// for it is dropped; no request is made (the server ends the link
  /// itself). Only a controller that already exists.
  ///
  /// A link made with showsRoute is kept, with its "Stop sharing", while the
  /// server still lists it ([_stillShown]).
  static Future<void> dropShareForRideEnd(String? rideId) async {
    final controller = _shared;
    final id = rideId?.trim() ?? '';
    if (controller == null || id.isEmpty) return;
    try {
      if (await controller._stillShown(id)) return;
      await controller._session.dropShare(id);
      controller._shareEnded.add(id);
      controller.notifyListeners();
    } catch (error) {
      AppLog.warning(
        'safety.share.drop_failed',
        extra: {'rideId': id, 'error': '$error'},
      );
    }
  }

  /// Contract v0.18.325 `shareTrip.ridePage.stopped`: after an early end the
  /// server lists a link made with showsRoute for as long as its page shows
  /// where the ride stopped. No answer: kept; the Share trip sheet asks
  /// again, and a kept link never outlives its own end.
  Future<bool> _stillShown(String rideId) async {
    final share = _session.shareFor(rideId);
    if (share == null || !share.isActive || !share.showsRoute) return false;
    return (await _session.getShare(rideId))?.isActive == true;
  }

  /// rider-u201: the session expired and Sign in replaced the trip screen,
  /// so no Stop control is left on screen. A running recording (the Safety
  /// Kit's or a Ride check card's) stops and is saved for the rider.
  static Future<void> stopRecordingForSessionExpiry() async {
    await _shared?.audio.stopIfRecording(reason: 'session_expired');
  }

  @visibleForTesting
  static set sharedForTest(SafetyController? controller) =>
      _shared = controller;

  static void resetShared() {
    // rider-u202: no recording outlives the rider's data.
    _shared?.audio.discardForWipe();
    RideCheckController.resetShared();
    _shared?.dispose();
    _shared = null;
    SafetyStore.resetShared();
    SafetyRepository.resetShared();
  }

  final SafetyRepository _events;
  final SafetyStore _session;
  final EmergencyCallService emergency;
  final SafetyAudioService audio;
  final RideCheckService rideCheck;
  bool loading = false;
  bool hasLoaded = false;
  String? error;

  List<SafetyEvent> get events => _events.events;

  SafetyPreferences get preferences => _session.preferences;
  RidePin get pin => _session.pin;
  List<EmergencyContact> get contacts => _session.contacts;
  RideCheckPolicy get rideCheckPolicy => _session.rideCheck;

  /// Contract v0.18.175 (contract.json#pinPerZone.rider): on movera-server
  /// the rider's own "PIN on all my rides" (Rider.safety.pinAlways).
  bool get pinAlways => _session.pinAlways ?? false;

  /// The zone asks for a PIN on every ride (features.pin, served from the
  /// zone's pickupPin.required since v0.18.175).
  bool get areaPinOn => ServerFeatures.of('pin') == true;

  /// R4 / v0.18.175: on movera-server On when the area or the rider's own
  /// choice asks for a PIN, else Off (was "Set per area").
  String pinStatusLabel() => !serverKeepsSettings
      ? (areaPinOn || pinAlways ? L10n.current.on : L10n.current.off)
      : preferences.pinRequired
      ? L10n.current.on
      : L10n.current.off;

  /// Turns the rider's own "PIN on all my rides" on or off (PATCH
  /// /rider/profile). A failure keeps the old value and sets [error].
  Future<void> setPinAlways(bool value) async {
    error = null;
    try {
      await _session.setPinAlways(value);
      record(SafetyKind.ridePin);
      AppLog.info('safety.pin.always', extra: {'on': value});
    } catch (_) {
      error = L10n.current.safetyPinUpdateFailed;
    }
    notifyListeners();
  }

  /// Reads the rider's choice again when the PIN page opens.
  Future<void> refreshPinAlways() async {
    await _session.refreshPinAlways();
    notifyListeners();
  }

  String contactsStatusLabel() {
    if (contacts.isEmpty) return L10n.current.safetyContactsNone;
    return L10n.current.safetyContactsCount(contacts.length);
  }

  String shareStatusLabel() {
    if (!preferences.tripShareEnabled) return L10n.current.off;
    return preferences.tripShareMode == TripShareMode.auto
        ? L10n.current.safetyShareEveryRide
        : L10n.current.safetyShareManual;
  }

  String rideCheckStatusLabel() =>
      rideCheckPolicy.enabled ? L10n.current.on : L10n.current.off;

  List<RideCheckEvent> pendingRideCheckEvents(String rideId) => rideCheck
      .events()
      .where(
        (event) =>
            event.rideId == rideId &&
            event.status == RideCheckStatus.pending &&
            event.payload['kind'] != 'sos',
      )
      .toList();

  Future<void> refreshRideCheckEvents(String rideId) async {
    await rideCheck.refresh(rideId);
    notifyListeners();
  }

  Future<void> resolveRideCheck(RideCheckEvent event) async {
    await rideCheck.resolve(event);
    notifyListeners();
  }

  void _publishSnapshot() {
    reportSafetySnapshot(
      jsonEncode({
        'pinRequired': preferences.pinRequired,
        'contacts': contacts.length,
        'tripShareEnabled': preferences.tripShareEnabled,
        'rideCheckEnabled': rideCheckPolicy.enabled,
      }),
    );
  }

  void record(SafetyKind kind, {String? rideId}) {
    _events.add(SafetyEvent(kind: kind, at: DateTime.now(), rideId: rideId));
  }

  /// Where the phone is for an SOS (tests replace it); see [lastSosPosition].
  static Future<SosPosition?> Function() locateForSos = lastSosPosition;

  /// Contract v0.7.0: the SOS reaches Movera with the phone's last GPS. True
  /// when Movera has it ("SOS sent"); false without a live ride.
  Future<bool> sos({String? rideId}) async {
    final id = rideId?.trim();
    if (id == null || id.isEmpty) return false;
    try {
      SosPosition? position;
      try {
        position = await locateForSos();
      } catch (_) {
        position = null;
      }
      final sent = await rideCheck.sos(rideId: id, position: position);
      if (!sent) return false;
      record(SafetyKind.sos, rideId: id);
      notifyListeners();
      return true;
    } catch (error, stackTrace) {
      AppLog.warning(
        'safety.sos.backend_failed',
        extra: {'rideId': id, 'error': error.toString()},
      );
      AppLog.error(
        'safety.sos.backend_failed.detail',
        error: error,
        stackTrace: stackTrace,
        extra: {'rideId': id},
      );
      rethrow;
    }
  }

  Future<void> load() async {
    loading = true;
    error = null;
    _publishSnapshot();
    // A trip screen loads this in its initState, while the buttons of the
    // screen under it listen: they are told right after that build.
    scheduleMicrotask(_tell);
    try {
      await _session.load();
      AppLog.info(
        'safety.loaded',
        extra: {
          'contacts': contacts.length,
          'pinRequired': preferences.pinRequired,
        },
      );
      _publishSnapshot();
      // A check queued by `moveraSimulateRideCheck` opens on the ride's own
      // screen (RideCheckController), not here.
    } catch (err) {
      error = L10n.current.safetyLoadFailed;
      AppLog.error('safety.load_failed');
    } finally {
      loading = false;
      hasLoaded = true;
      _tell();
    }
  }

  /// A load outlives a sign-out: a disposed controller tells nobody.
  void _tell() {
    if (!_disposed) notifyListeners();
  }

  Future<void> setPinRequired(bool value) async {
    error = null;
    try {
      await _session.patchPreferences(preferences.copyWith(pinRequired: value));
      record(SafetyKind.ridePin);
      AppLog.info('safety.pin.required', extra: {'on': value});
    } catch (_) {
      error = L10n.current.safetyPinUpdateFailed;
    }
    notifyListeners();
  }

  Future<void> rotatePin() async {
    error = null;
    try {
      await _session.rotatePin();
      AppLog.info('safety.pin.rotated');
    } catch (_) {
      error = L10n.current.safetyPinChangeFailed;
    }
    notifyListeners();
  }

  Future<void> addContact({
    required String name,
    required String phone,
    String relationship = 'Other',
    bool shareTrips = false,
  }) async {
    error = null;
    try {
      await _session.createContact(
        name: name,
        phone: phone,
        relationship: relationship,
        shareTrips: shareTrips,
      );
      AppLog.info('safety.contact.created');
    } on SafetyException catch (err) {
      error = err.message;
      rethrow;
    } catch (err) {
      // LIVE-21: how many is the admin's number per country; the server
      // refuses past it.
      error = err is ApiError && err.reason == 'too_many_contacts'
          ? L10n.current.contactLimit
          : L10n.current.safetyContactSaveFailed;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> editContact(EmergencyContact contact) async {
    error = null;
    try {
      await _session.updateContact(contact);
    } on SafetyException catch (err) {
      error = err.message;
      rethrow;
    } finally {
      notifyListeners();
    }
    if (!contact.shareTrips) await _unselectForTripShare(contact.id);
  }

  /// rider-u204: "Share trips" switched off in the contact editor also
  /// takes the contact out of the Trip share selection, so the two agree.
  Future<void> _unselectForTripShare(String id) async {
    final selected = preferences.tripShareContactIds;
    if (!selected.contains(id)) return;
    try {
      await _session.patchPreferences(
        preferences.copyWith(
          tripShareContactIds: [
            for (final item in selected)
              if (item != id) item,
          ],
        ),
      );
    } catch (err) {
      // Not sent the trip either way: startShare reads the contact.
      AppLog.warning('safety.share.unselect_failed', extra: {'error': '$err'});
    }
    notifyListeners();
  }

  Future<void> removeContact(String id) async {
    error = null;
    try {
      await _session.deleteContact(id);
    } catch (_) {
      error = L10n.current.safetyContactDeleteFailed;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// FLOW-15: a failed change is reported through [error] (and rethrown so
  /// the screen can say so) instead of escaping as an unhandled error.
  Future<void> makePrimary(String id) async {
    error = null;
    try {
      await _session.setPrimary(id);
    } catch (_) {
      error = L10n.current.safetyPrimaryChangeFailed;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> setTripShare({
    bool? enabled,
    TripShareMode? mode,
    List<String>? contactIds,
  }) async {
    error = null;
    try {
      await _session.patchPreferences(
        preferences.copyWith(
          tripShareEnabled: enabled,
          tripShareMode: mode,
          tripShareContactIds: contactIds,
        ),
      );
    } catch (_) {
      error = L10n.current.safetyShareUpdateFailed;
    }
    notifyListeners();
  }

  /// rider-u204: the trip goes to the trusted contacts that exist now, are
  /// enabled, and are ticked on Trip share or marked "Share trips" (what
  /// the Trip share page shows as ticked), never to a stored id of a
  /// contact that was deleted or disabled.
  List<String> get tripShareRecipients {
    // Contract `shareTrip.rider`: the sheet lists the contacts with
    // shareTrips on. The Trip share page's own ticks are the rider's Trip
    // share setting, so they count only while that setting is on.
    final selected = preferences.tripShareEnabled
        ? preferences.tripShareContactIds
        : const <String>[];
    return [
      for (final contact in contacts)
        if (contact.isEnabled &&
            (contact.shareTrips || selected.contains(contact.id)))
          contact.id,
    ];
  }

  Future<TripShare> startShare(String rideId) async {
    final share = await _session.startShare(
      rideId,
      contactIds: tripShareRecipients,
    );
    record(SafetyKind.shareTrip, rideId: rideId);
    notifyListeners();
    return share;
  }

  /// Share my trip (contract v0.18.116 `contract.json#shareTrip.setting`):
  /// the zone's "Riders can share a live trip link" switch as the server
  /// serves it (`shareTrip.on` = `features.shareTrip`; on until it says
  /// otherwise). Off hides Share trip. The phone's own Trip share setting
  /// ([SafetyPreferences.tripShareEnabled]) does not gate the button any
  /// more: it only chooses "share every ride" and the ticked contacts.
  bool get shareTripOn => const FeatureFlags().safetyShareTrip;

  /// Trips whose share the server refused with 403 `share_trip_off` (the
  /// switch went off mid-trip): the button hides and the sheet says so.
  final Set<String> _shareRefused = {};

  bool shareRefusedFor(String rideId) => _shareRefused.contains(rideId);

  /// Trips whose link ended by itself (drop-off, 410 `share_ended`).
  final Set<String> _shareEnded = {};

  /// True when the trip's link ended by itself (not by "Stop sharing").
  /// A live link of the trip (a new one, or one the server lists) clears it.
  bool shareEndedFor(String rideId) =>
      _shareEnded.contains(rideId) && shareFor(rideId)?.isActive != true;

  /// The trip's share ([TripShare.url] while live), if this phone has one.
  TripShare? shareFor(String rideId) => _session.shareFor(rideId);

  /// Asks the server whether [rideId] still has a live link (best effort).
  /// A link this phone held that the server no longer lists ended by
  /// itself (drop-off) unless the rider stopped it.
  Future<void> refreshShare(String rideId) async {
    if (rideId.trim().isEmpty) return;
    // Another trip: an old trip's "ended" does not follow the rider.
    _shareEnded.removeWhere((id) => id != rideId);
    final before = _session.shareFor(rideId);
    final epoch = _session.shareEpoch(rideId);
    final after = await _session.getShare(rideId);
    // A new link or a "Stop sharing" made while the GET was out: its answer
    // is stale and changes nothing. A manual stop is not "ended", so the
    // rider can share the live trip again.
    if (_session.shareEpoch(rideId) != epoch) {
      notifyListeners();
      return;
    }
    if (after?.isActive == true) {
      _shareEnded.remove(rideId);
    } else if (before != null && before.canSend) {
      _shareEnded.add(rideId);
    }
    notifyListeners();
  }

  /// The link to send for [rideId]: the one this phone holds while it is
  /// live, else the server's (`POST /rider/trips/{tripId}/share`, the same
  /// Idempotency-Key until sharing stops). So a second tap, or sending to
  /// three contacts, reuses one link.
  Future<String> shareLink(String rideId) async {
    final kept = _session.shareFor(rideId);
    if (kept != null && kept.canSend) return kept.url!;
    try {
      final share = await startShare(rideId);
      final url = share.url ?? '';
      if (url.isEmpty) {
        throw SafetyException('NO_LINK', L10n.current.tripSharingFailed);
      }
      _shareRefused.remove(rideId);
      _shareEnded.remove(rideId);
      return url;
    } on ApiError catch (error) {
      if (error.reason == 'share_trip_off') _shareRefused.add(rideId);
      if (error.statusCode == 410) _shareEnded.add(rideId);
      notifyListeners();
      rethrow;
    }
  }

  /// Rides already shared automatically (one share per ride).
  final Set<String> _autoShared = {};

  /// rider-u217: with Trip share on and "Automatically share every ride"
  /// chosen, the trip screen calls this when the trip starts. It shares the
  /// ride once with the trip-share contacts; with no such contact, or the
  /// mode off, it does nothing. On movera-server (contract
  /// `shareTrip.autoShare`, owner Q4) it makes no link itself: it calls
  /// [openSheet] once, so the Share trip sheet opens at trip start.
  Future<TripShare?> autoShareRide(
    String rideId, {
    Future<void> Function()? openSheet,
  }) async {
    final id = rideId.trim();
    if (id.isEmpty || !_autoShared.add(id)) return null;
    try {
      if (!hasLoaded) await load();
      // Share my trip: on movera-server a link goes out only from the
      // rider's own tap (the server sends nothing to a contact), so no
      // link is made here: the Share trip sheet opens once instead.
      if (shareTripOn &&
          _session.sharesByLink &&
          preferences.tripShareEnabled &&
          preferences.tripShareMode == TripShareMode.auto) {
        if (openSheet != null) await openSheet();
        return null;
      }
      if (!shareTripOn ||
          _session.sharesByLink ||
          !preferences.tripShareEnabled ||
          preferences.tripShareMode != TripShareMode.auto ||
          tripShareRecipients.isEmpty) {
        return null;
      }
      final share = await startShare(id);
      AppLog.info(
        'safety.share.auto_started',
        extra: {'rideId': id, 'contacts': share.contactIds.length},
      );
      return share;
    } catch (error) {
      // A later trip screen for this ride may try again.
      _autoShared.remove(id);
      AppLog.warning(
        'safety.share.auto_failed',
        extra: {'rideId': id, 'error': '$error'},
      );
      return null;
    }
  }

  Future<void> stopShare(String rideId) async {
    await _session.stopShare(rideId);
    _shareEnded.remove(rideId);
    notifyListeners();
  }

  Future<void> setRideCheck(bool enabled) async {
    error = null;
    try {
      await rideCheck.setEnabled(enabled);
    } catch (_) {
      error = L10n.current.safetyRideCheckUpdateFailed;
    }
    notifyListeners();
  }
}
