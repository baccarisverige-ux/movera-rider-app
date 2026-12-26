import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/core/utils/request_id.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/ride_check_shown.dart';
import 'package:movera_rider/features/safety/data/ride_check_unsent.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/audio_recording.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:movera_rider/features/safety/domain/phone_e164.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/domain/ride_pin.dart';
import 'package:movera_rider/features/safety/domain/safety_preferences.dart';
import 'package:movera_rider/features/safety/domain/trip_share.dart';
import 'package:movera_rider/l10n/l10n.dart';

class SafetyException implements Exception {
  const SafetyException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => 'SafetyException($code, $message)';
}

/// Cached + remote Safety store. Screens never talk to this type's data sources.
class SafetyStore {
  SafetyStore({
    SafetyLocalDataSource? local,
    SafetyRemoteDataSource? remote,
    ApiClient? api,
    SosSender? sos,
    RideCheckReporter? rideCheckReporter,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _local = local ?? PreferencesSafetyLocalDataSource(),
       _remote = remote ?? _remoteFor(api ?? AppScope.instance.api),
       _sos =
           sos ?? _sosFor(remote == null ? api ?? AppScope.instance.api : api),
       _reporter =
           rideCheckReporter ??
           _reporterFor(remote == null ? api ?? AppScope.instance.api : api);

  /// Contract v0.12.0 §22: on the contract wire a Ride check is reported to
  /// movera-server's `POST /rider/trips/{tripId}/ride-check`.
  static RideCheckReporter? _reporterFor(ApiClient? api) =>
      api != null && api.contractWire ? RideCheckReporter(api) : null;
  final RideCheckReporter? _reporter;
  final DateTime Function() _clock;

  late final RideCheckResend? _resend = switch (_reporter) {
    null => null,
    final reporter => RideCheckResend(
      reporter: reporter,
      clock: _clock,
      read: _unsentRideChecks,
      write: _keepUnsent,
    ),
  };

  /// Sends again what the rider answered on a Ride check and the server has
  /// not confirmed. Called when the app opens and when it is online again.
  Future<void> sendUnsentRideChecks() async {
    final resend = _resend;
    if (resend == null || resend.ended) return;
    try {
      if (!_loaded && !await _phoneHasUnsent()) return;
      await _ensure();
      await resend.run();
    } catch (error) {
      AppLog.warning(
        'safety.ridecheck.unsent_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
  }

  /// A look at what the phone holds: at the app's start nothing is loaded
  /// and nothing is asked of the server when there is nothing to send.
  Future<bool> _phoneHasUnsent() async {
    final local = _local;
    if (local is! PreferencesSafetyLocalDataSource || local.memoryOnly) {
      return true;
    }
    final prefs = await PreferencesStore.load();
    if (prefs.getString(RideCheckShownKept.prefKey) != null) return true;
    final kept = prefs.getString(PreferencesSafetyLocalDataSource.cacheKey);
    return kept?.contains('"${RideCheckUnsent.field}"') ?? false;
  }

  final _shownKept = RideCheckShownKept();

  Future<List<({String id, RideCheckEvent event})>> _unsentRideChecks() async =>
      [
        for (final event in await _shownKept.read())
          (id: RideCheckShownKept.idFor(event.eventId), event: event),
        for (final event in _cache.events)
          if (RideCheckUnsent.of(event) != null)
            (id: event.eventId, event: event),
      ];

  Future<void> _keepUnsent(
    String id,
    RideCheckUnsent? unsent, {
    bool stored = false,
    bool known = false,
  }) async {
    if (_resend?.ended ?? true) return;
    final shown = RideCheckShownKept.checkIdOf(id);
    if (shown != null) {
      await _shownKept.update(shown, unsent);
    } else {
      await _updateCheck(id, (event) {
        final next = unsent?.on(event) ?? RideCheckUnsent.off(event);
        return stored ? _with(next, 'detailsStored') : next;
      });
    }
    if (known) await rideCheckKnown(shown ?? id);
  }

  static RideCheckEvent _with(RideCheckEvent event, String field) =>
      event.copyWith(payload: {...event.payload, field: true});

  Future<void> _updateCheck(
    String checkId,
    RideCheckEvent Function(RideCheckEvent event) next,
  ) async {
    if (!_cache.events.any((event) => event.eventId == checkId)) return;
    _cache.events = [
      for (final event in _cache.events)
        if (event.eventId == checkId) next(event) else event,
    ];
    await _local.save(_cache);
  }

  /// True when Ride checks go to movera-server (live builds).
  bool get reportsRideCheck => _reporter != null;

  /// Reports that the card for [checkId] showed (no answer yet). Does
  /// nothing without the contract wire.
  Future<void> reportRideCheckShown({
    required String tripId,
    required String checkId,
    required RideCheckTrigger trigger,
    required DateTime at,
  }) async {
    final resend = _resend;
    if (resend == null || resend.ended) return;
    // Kept before the first try, as an SOS.
    await _shownKept.add(tripId, checkId, trigger, at);
    // Signed out meanwhile: nothing stays.
    if (resend.ended) return _shownKept.update(checkId, null);
    await resend.sendNow(RideCheckShownKept.idFor(checkId));
  }

  final Set<String> _knownChecks = {};

  /// Movera has a report of [checkId], or asked it itself.
  Future<void> rideCheckKnown(String checkId) async {
    if (_resend?.ended ?? true) return;
    _knownChecks.add(checkId);
    await _shownKept.update(checkId, null);
    await _updateCheck(
      checkId,
      (event) => _with(event, RideCheckUnsent.knownField),
    );
  }

  /// Contract v0.7.0: on the contract wire the SOS goes to movera-server's
  /// `POST /rider/trips/{tripId}/sos`; the mock dialect keeps its safety event.
  static SosSender? _sosFor(ApiClient? api) =>
      api != null && api.contractWire ? SosSender(api) : null;
  final SosSender? _sos;

  /// Sends the rider's SOS for [tripId] with the phone's last [position].
  /// True when Movera has it; false when the trip is not live.
  Future<bool> sendSos(String tripId, {SosPosition? position}) async {
    final sender = _sos;
    if (sender != null) return sender.send(tripId, position: position);
    await postEvent(
      RideCheckEvent(
        eventId: 'ev_${newRequestId()}',
        rideId: tripId,
        type: RideCheckEventType.manualSafetyCheck,
        at: DateTime.now().toUtc(),
        payload: {
          'kind': 'sos',
          'action': 'call_112',
          if (position != null) 'position': position.toJson(),
        },
      ),
    );
    return true;
  }

  /// Audit Phase 5 (P5-R3): movera-server serves none of the Safety paths
  /// (`/safety/*`, `/rides/{id}/share`, `/rides/{id}/safety-*`; not in the
  /// contract), so on the contract wire nothing is asked and every change
  /// says so, instead of a 404 behind a generic failure.
  ///
  /// BASE B13 (contract v0.18.26 §47; owner 2026-11-04 "Yes, same as
  /// drivers"): the emergency contacts are the exception, kept on the
  /// server (`GET|PUT /rider/emergency-contacts`).
  static SafetyRemoteDataSource _remoteFor(ApiClient api) => api.contractWire
      ? ContractContactsRemoteDataSource(api)
      : ApiSafetyRemoteDataSource(api);

  /// True on movera-server: Share my trip is a live link the rider's own
  /// phone sends (`/rider/trips/{tripId}/share`).
  bool get sharesByLink => _remote is ContractContactsRemoteDataSource;

  /// False when the server keeps no Safety settings (the contract wire).
  bool get served => _remote is! UnservedSafetyRemoteDataSource;

  static SafetyStore? _shared;
  static SafetyStore get shared => _shared ??= SafetyStore();
  static void resetShared() {
    _shared?._resend?.end();
    _shared = null;
  }

  @visibleForTesting
  static set sharedForTest(SafetyStore? store) => _shared = store;

  final SafetyLocalDataSource _local;
  final SafetyRemoteDataSource _remote;
  SafetyCache _cache = SafetyCache();
  bool _loaded = false;
  bool failNextWrite = false;

  SafetyPreferences get preferences => _cache.preferences;

  /// Contract v0.18.175: the rider's own "PIN on all my rides" on
  /// movera-server (null until read, or when the server keeps none).
  bool? pinAlways;

  /// Reads [pinAlways] again (the Safety PIN page opens it).
  Future<void> refreshPinAlways() async {
    final remote = _remote;
    if (remote is! ContractContactsRemoteDataSource) return;
    try {
      pinAlways = await remote.getPinAlways();
    } catch (error) {
      AppLog.warning(
        'safety.pin_always_read_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
  }

  /// Saves [pinAlways] on the server; throws when it could not.
  Future<void> setPinAlways(bool on) async {
    final remote = _remote;
    if (remote is! ContractContactsRemoteDataSource) {
      throw SafetyException(
        UnservedSafetyRemoteDataSource.code,
        L10n.current.safetyNotOnServer,
      );
    }
    pinAlways = await remote.setPinAlways(on);
  }

  RidePin get pin => _cache.pin;
  List<EmergencyContact> get contacts => List.unmodifiable(_cache.contacts);

  /// movera-server keeps no rider setting for Ride check: Movera sets it per
  /// zone. An "off" or numbers an older build left on this phone do not
  /// count there, the rider has no switch to undo them.
  RideCheckPolicy get rideCheck =>
      served ? _cache.rideCheck : const RideCheckPolicy();
  List<RideCheckEvent> get rideCheckEvents => List.unmodifiable(_cache.events);

  Future<void> load() async {
    _cache = await _local.load();
    // Share my trip: a kept share past its end (the link's 6 h cap) is not
    // kept; its URL is dead.
    final kept = _cache.shares.length;
    _cache.shares.removeWhere((_, share) => share.expired);
    if (_cache.shares.length != kept) await _local.save(_cache);
    // A cached per-user PIN cannot prove that the current ride still uses it.
    // Never display cached digits after a network failure or while refreshing.
    _cache.pin = RidePin.unavailable;
    if (!served) {
      final remote = _remote;
      if (remote is ContractContactsRemoteDataSource) {
        try {
          // The one-time upload of the contacts this phone kept before.
          _cache.contacts = await remote.syncContacts(_cache.contacts);
          await _local.save(_cache);
        } catch (error) {
          AppLog.warning(
            'safety.contacts_sync_failed',
            extra: {'error': error.runtimeType.toString()},
          );
        }
      }
      // Contract v0.18.175 (contract.json#pinPerZone.riderChoice).
      await refreshPinAlways();
      _loaded = true;
      return;
    }
    try {
      final prefs = await _remote.getPreferences();
      final pin = await _remote.getPin();
      final contacts = await _remote.listContacts();
      final policy = await _remote.getRideCheck();
      _cache.preferences = prefs;
      _cache.pin = pin;
      _cache.contacts = contacts;
      _cache.rideCheck = policy;
      await _local.save(_cache);
    } catch (error, stackTrace) {
      // Offline: cached display data only. PIN/events remain server-authoritative
      // when the real backend is connected. Keep the degraded mode observable.
      AppLog.error(
        'safety.remote_load_failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
    _loaded = true;
  }

  Future<void> _ensure() async {
    if (!_loaded) await load();
  }

  /// rider-r3-1: [keep] runs before the optimistic change and returns how
  /// to undo it. A failed write undoes only its own slice of the cache, so
  /// answers, events, recordings and contacts saved by other writes while
  /// it was in flight stay.
  Future<T> _write<T>(
    Future<T> Function() remote,
    T optimistic,
    void Function(T value) apply, {
    required void Function() Function() keep,
  }) async {
    await _ensure();
    final undo = keep();
    apply(optimistic);
    await _local.save(_cache);
    if (failNextWrite) {
      failNextWrite = false;
      undo();
      await _local.save(_cache);
      throw const SafetyException('SERVER_ERROR', 'Simulated write failure');
    }
    try {
      final confirmed = await remote();
      apply(confirmed);
      await _local.save(_cache);
      return confirmed;
    } catch (error) {
      undo();
      await _local.save(_cache);
      rethrow;
    }
  }

  void Function() _keepPreferences() {
    final previous = _cache.preferences;
    return () => _cache.preferences = previous;
  }

  void Function() _keepContacts() {
    final previous = [..._cache.contacts];
    return () => _cache.contacts = previous;
  }

  void Function() _keepEvent(String eventId) {
    final previous = _cache.events.where((e) => e.eventId == eventId);
    final before = previous.isEmpty ? null : previous.last;
    return () => _cache.events = [
      for (final event in _cache.events)
        // The rider's last answers, not sent yet, are never undone.
        if (event.eventId != eventId || RideCheckUnsent.of(event) != null)
          event
        else if (before != null)
          before,
      if (before != null && !_cache.events.any((e) => e.eventId == eventId))
        before,
    ];
  }

  /// The server's contact list is replaced as a whole, so a change is made
  /// only on the list read from it: a read that failed at the start is done
  /// again ([_readContacts]). When it fails too, the change fails and
  /// nothing is sent.
  bool get _contactsUnread {
    final remote = _remote;
    return remote is ContractContactsRemoteDataSource && !remote.contactsRead;
  }

  Future<void> _readContacts() async {
    final remote = _remote as ContractContactsRemoteDataSource;
    _cache.contacts = await remote.syncContacts(_cache.contacts);
    await _local.save(_cache);
  }

  Future<SafetyPreferences> patchPreferences(SafetyPreferences next) {
    return _write(
      () => _remote.patchPreferences(next),
      next.copyWith(updatedAt: DateTime.now().toUtc()),
      (value) => _cache.preferences = value,
      keep: _keepPreferences,
    );
  }

  Future<RidePin> rotatePin({String? idempotencyKey}) async {
    await _ensure();
    if (failNextWrite) {
      failNextWrite = false;
      throw const SafetyException('SERVER_ERROR', 'Simulated write failure');
    }
    final confirmed = await _remote.rotatePin(idempotencyKey: idempotencyKey);
    _cache.pin = confirmed.copyWith(
      requiredForStart: _cache.preferences.pinRequired,
    );
    await _local.save(_cache);
    return _cache.pin;
  }

  Future<EmergencyContact> createContact({
    required String name,
    required String phone,
    String relationship = 'Other',
    bool shareTrips = false,
    bool isEnabled = true,
    String? idempotencyKey,
  }) async {
    await _ensure();
    final e164 = SwedishPhone.toE164(phone);
    if (e164 == null) {
      throw SafetyException('INVALID_PHONE', L10n.current.contactInvalidPhone);
    }
    if (_contactsUnread) await _readContacts();
    if (_cache.contacts.any((c) => c.phoneE164 == e164)) {
      throw SafetyException(
        'DUPLICATE_PHONE',
        L10n.current.contactDuplicatePhone,
      );
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw SafetyException('INVALID_NAME', L10n.current.contactInvalidName);
    }
    final now = DateTime.now().toUtc();
    final contact = EmergencyContact(
      id: 'ec_${newRequestId()}',
      userId: _cache.preferences.userId,
      name: trimmed,
      phoneE164: e164,
      relationship: kEmergencyContactRelationships.contains(relationship)
          ? relationship
          : 'Other',
      isPrimary: _cache.contacts.isEmpty,
      shareTrips: shareTrips,
      isEnabled: isEnabled,
      createdAt: now,
      updatedAt: now,
    );
    return _write(
      () => _remote.createContact(contact, idempotencyKey: idempotencyKey),
      contact,
      (value) {
        // FLOW-20: the confirmed row replaces the optimistic one even when
        // the server assigns its own id.
        final next = [
          ..._cache.contacts.where(
            (c) => c.id != value.id && c.id != contact.id,
          ),
          value,
        ];
        if (value.isPrimary) {
          _cache.contacts = [
            for (final item in next)
              item.copyWith(isPrimary: item.id == value.id),
          ];
        } else {
          _cache.contacts = next;
        }
      },
      keep: _keepContacts,
    );
  }

  Future<EmergencyContact> updateContact(EmergencyContact contact) async {
    final e164 =
        SwedishPhone.toE164(contact.phoneE164) ??
        (RegExp(r'^\+46\d{7,10}$').hasMatch(contact.phoneE164)
            ? contact.phoneE164
            : null);
    if (e164 == null) {
      throw SafetyException('INVALID_PHONE', L10n.current.contactInvalidPhone);
    }
    if (contact.name.trim().isEmpty) {
      throw SafetyException('INVALID_NAME', L10n.current.contactInvalidName);
    }
    await _ensure();
    if (_contactsUnread) await _readContacts();
    if (_cache.contacts.any((c) => c.phoneE164 == e164 && c.id != contact.id)) {
      throw SafetyException(
        'DUPLICATE_PHONE',
        L10n.current.contactDuplicatePhone,
      );
    }
    final next = contact.copyWith(
      phoneE164: e164,
      name: contact.name.trim(),
      updatedAt: DateTime.now().toUtc(),
    );
    return _write(
      () => _remote.updateContact(next),
      next,
      (value) => _cache.contacts = _withContact(_cache.contacts, value),
      keep: _keepContacts,
    );
  }

  Future<void> deleteContact(String id) async {
    await _ensure();
    if (_contactsUnread) await _readContacts();
    final previous = [..._cache.contacts];
    _cache.contacts = _cache.contacts.where((c) => c.id != id).toList();
    if (_cache.contacts.isNotEmpty &&
        !_cache.contacts.any((c) => c.isPrimary)) {
      _cache.contacts[0] = _cache.contacts[0].copyWith(isPrimary: true);
    }
    await _local.save(_cache);
    try {
      await _remote.deleteContact(id);
    } catch (_) {
      _cache.contacts = previous;
      await _local.save(_cache);
      rethrow;
    }
  }

  Future<List<EmergencyContact>> setPrimary(String id) async {
    await _ensure();
    if (_contactsUnread) await _readContacts();
    final optimistic = [
      for (final item in _cache.contacts)
        item.copyWith(isPrimary: item.id == id),
    ];
    return _write(
      () => _remote.setPrimary(id),
      optimistic,
      (value) => _cache.contacts = value,
      keep: _keepContacts,
    );
  }

  Future<TripShare> startShare(
    String rideId, {
    List<String>? contactIds,
  }) async {
    if (rideId.trim().isEmpty) {
      throw SafetyException('NO_RIDE', L10n.current.shareNoRide);
    }
    final ids =
        contactIds ??
        _cache.contacts
            .where((c) => c.shareTrips && c.isEnabled)
            .map((c) => c.id)
            .toList();
    _shareEpoch[rideId] = (_shareEpoch[rideId] ?? 0) + 1;
    final token = 'tok_${newRequestId()}';
    final now = DateTime.now().toUtc();
    final optimistic = TripShare(
      shareId: 'share_$rideId',
      rideId: rideId,
      userId: _cache.preferences.userId,
      contactIds: ids,
      startedAt: now,
      expiresAt: now.add(const Duration(hours: 6)),
      shareToken: token,
      isActive: true,
    );
    // Share my trip: one Idempotency-Key per link of the trip, kept until
    // sharing stops, so a second tap (or a retry after a lost answer) gets
    // the same link back from the server instead of a new one.
    final key = _shareKeys[rideId] ??= newIdempotencyKey('share-trip');
    try {
      return await _write(
        () => _remote.startShare(rideId, contactIds: ids, idempotencyKey: key),
        optimistic,
        (value) => _cache.shares[rideId] = value,
        keep: () {
          final previous = _cache.shares[rideId];
          return () => previous == null
              ? _cache.shares.remove(rideId)
              : _cache.shares[rideId] = previous;
        },
      );
    } on ApiError catch (error) {
      // A refusal (403 share_trip_off, 409 trip_not_live, 410 ended) is
      // final for this key: the next tap asks afresh. A lost answer or a
      // server error keeps the key, so the retry gets the same link.
      final status = error.statusCode ?? 0;
      if (status >= 400 && status < 500) _shareKeys.remove(rideId);
      if (status == 410) await endShare(rideId);
      rethrow;
    }
  }

  /// The Idempotency-Key of the trip's current link (see [startShare]).
  final Map<String, String> _shareKeys = {};

  /// Counts the links asked for or stopped per trip: a GET answer older
  /// than a POST or a stop made after it was sent is ignored (it would wipe
  /// the new link, or bring the stopped one back).
  final Map<String, int> _shareEpoch = {};

  /// The trip's share epoch now: a caller that reads it before [getShare]
  /// and again after can tell that a POST or a "Stop sharing" happened in
  /// between, so the GET answer is stale and must change nothing (a manual
  /// stop is never "ended by itself", #717 NO-GO).
  int shareEpoch(String rideId) => _shareEpoch[rideId] ?? 0;

  Future<TripShare?> getShare(String rideId) async {
    await _ensure();
    final epoch = _shareEpoch[rideId] ?? 0;
    bool stale() => (_shareEpoch[rideId] ?? 0) != epoch;
    try {
      final live = await _remote.getShare(rideId);
      if (stale()) return _cache.shares[rideId];
      if (live != null) {
        // The server lists live links without their URL (it keeps only a
        // hash), so a link this phone still holds stays, but only while the
        // server lists THAT link (the same shareId): a link stopped from
        // another phone is never sent again. A trip with no live link (it
        // ended at drop-off) keeps the share as ended, without its link.
        final kept = _cache.shares[rideId];
        final remote = _remote;
        final listed = remote is ContractContactsRemoteDataSource
            ? remote.liveShareIds
            : {live.shareId};
        _cache.shares[rideId] = !live.isActive
            ? (kept ?? live).ended()
            : (live.url == null &&
                      kept != null &&
                      kept.canSend &&
                      listed.contains(kept.shareId)
                  ? kept
                  : live);
        if (_cache.shares[rideId]?.canSend != true) _shareKeys.remove(rideId);
        await _local.save(_cache);
      }
      return _cache.shares[rideId];
    } on ApiError catch (error) {
      // 410: the link ended by itself (drop-off). Not an error: ended.
      if (error.statusCode == 410 && !stale()) {
        final kept = _cache.shares[rideId];
        if (kept != null) _cache.shares[rideId] = kept.ended();
        _shareKeys.remove(rideId);
        await _local.save(_cache);
        return _cache.shares[rideId];
      }
      AppLog.error('safety.share_refresh_failed', error: error);
      return _cache.shares[rideId];
    } catch (error, stackTrace) {
      AppLog.error(
        'safety.share_refresh_failed',
        error: error,
        stackTrace: stackTrace,
        extra: {'rideId': rideId},
      );
      return _cache.shares[rideId];
    }
  }

  /// The trip is over, so the share kept for [rideId] (its link) leaves
  /// the phone. No request: the server ends the link itself at drop-off.
  Future<void> dropShare(String rideId) async {
    await _ensure();
    _shareKeys.remove(rideId);
    if (_cache.shares.remove(rideId) == null) return;
    await _local.save(_cache);
  }

  /// Marks the share of [rideId] as ended (the server answered 410).
  Future<void> endShare(String rideId) async {
    await _ensure();
    _shareKeys.remove(rideId);
    final kept = _cache.shares[rideId];
    _cache.shares[rideId] =
        (kept ?? TripShare(shareId: '', rideId: rideId, userId: '')).ended();
    await _local.save(_cache);
  }

  /// The share kept for [rideId], if any.
  TripShare? shareFor(String rideId) => _cache.shares[rideId];

  Future<void> stopShare(String rideId) async {
    await _ensure();
    final previous = _cache.shares[rideId];
    // The link is not kept after sharing stops; the next share is a new
    // link with a new Idempotency-Key.
    final current = previous?.ended();
    if (current != null) _cache.shares[rideId] = current;
    // A GET sent before this stop and answered after it is stale: it must
    // not bring the stopped link back as live (#717 NO-GO).
    _shareEpoch[rideId] = (_shareEpoch[rideId] ?? 0) + 1;
    final key = _shareKeys.remove(rideId);
    await _local.save(_cache);
    try {
      await _remote.stopShare(rideId);
    } catch (_) {
      if (key != null) _shareKeys[rideId] = key;
      if (previous != null) _cache.shares[rideId] = previous;
      await _local.save(_cache);
      rethrow;
    }
  }

  Future<RideCheckPolicy> patchRideCheck(bool enabled) {
    final next = _cache.rideCheck.copyWith(
      enabled: enabled,
      updatedAt: DateTime.now().toUtc(),
    );
    return _write(
      () => _remote.patchRideCheck(next),
      next,
      (value) {
        _cache.rideCheck = value;
        _cache.preferences = _cache.preferences.copyWith(
          rideCheckEnabled: value.enabled,
        );
      },
      keep: () {
        final policy = _cache.rideCheck;
        final enabled = _cache.preferences.rideCheckEnabled;
        return () {
          _cache.rideCheck = policy;
          _cache.preferences = _cache.preferences.copyWith(
            rideCheckEnabled: enabled,
          );
        };
      },
    );
  }

  Future<RideCheckEvent> postEvent(RideCheckEvent event) async {
    await _ensure();
    final existing = _cache.events.where((e) => e.eventId == event.eventId);
    if (existing.isNotEmpty) return existing.first;
    final lastResolved = _cache.events.where(
      (e) => e.status == RideCheckStatus.resolved,
    );
    if (lastResolved.isNotEmpty) {
      final latest = lastResolved.last.at;
      if (event.at.isBefore(latest) || event.at.isAtSameMomentAs(latest)) {
        return event.copyWith(status: RideCheckStatus.stale);
      }
    }
    return _write(() => _remote.postSafetyEvent(event), event, (value) {
      // rider-u197: a card closed while its open was being sent stays
      // closed, with the answers saved on this device.
      final local = _cache.events
          .where((e) => e.eventId == value.eventId)
          .lastOrNull;
      final kept = local?.status == RideCheckStatus.resolved
          ? value.copyWith(
              status: RideCheckStatus.resolved,
              payload: {...value.payload, ...local!.payload},
            )
          : value;
      _cache.events = [
        ..._cache.events.where((e) => e.eventId != value.eventId),
        kept,
      ];
    }, keep: () => _keepEvent(event.eventId));
  }

  Future<List<RideCheckEvent>> refreshEvents(String rideId) async {
    if (rideId.trim().isEmpty) return const [];
    await _ensure();
    final events = await _remote.listSafetyEvents(rideId);
    _cache.events = [
      for (final event in _cache.events)
        if (event.rideId != rideId) event,
      ...events,
    ];
    await _local.save(_cache);
    return events;
  }

  Future<RideCheckEvent> respondEvent({
    required String rideId,
    required String eventId,
    required String action,
  }) async {
    final current = _cache.events.firstWhere(
      (e) => e.eventId == eventId,
      orElse: () => RideCheckEvent(
        eventId: eventId,
        rideId: rideId,
        type: RideCheckEventType.manualSafetyCheck,
        at: DateTime.now().toUtc(),
      ),
    );
    final next = current.copyWith(
      status: action == 'resolved'
          ? RideCheckStatus.resolved
          : RideCheckStatus.acknowledged,
    );
    return _write(
      () => _remote.respondSafetyEvent(
        rideId: rideId,
        eventId: eventId,
        action: action,
      ),
      next,
      (value) {
        _cache.events = [
          for (final item in _cache.events)
            if (item.eventId == value.eventId)
              // RC5: the answers saved on this device stay with the event
              // even when the server's copy does not echo them.
              value.copyWith(payload: {...item.payload, ...value.payload})
            else
              item,
        ];
      },
      keep: () => _keepEvent(eventId),
    );
  }

  /// The Ride check events saved on this device for [rideId], without a
  /// network call. Trip details read this, and may open before Safety has
  /// loaded.
  Future<List<RideCheckEvent>> cachedRideCheckEvents(String rideId) async {
    final id = rideId.trim();
    if (id.isEmpty) return const [];
    final source = _loaded ? _cache : await _local.load();
    return [
      for (final event in source.events)
        if (event.rideId == id && isRideCheckEvent(event)) event,
    ];
  }

  /// RC4/RC5: keeps [submission]'s answers on the trip's Ride check event
  /// on this device first, so the trip's details have them even when the
  /// server cannot be reached, then sends them with the rider, driver and
  /// trip details. A send failure is rethrown; the saved answers stay.
  Future<RideCheckReceipt> submitRideCheckAnswers(
    RideCheckSubmission submission,
  ) async {
    await keepRideCheckAnswers(submission);
    final reporter = _reporter;
    final resend = _resend;
    if (resend != null && submission.isFinal) {
      final sent = await resend.sendNow(submission.checkId);
      return RideCheckReceipt(
        checkId: submission.checkId,
        alertId: submission.alert && sent != null
            ? sent.incidentId ?? sent.checkId
            : null,
      );
    }
    if (reporter != null) {
      // Contract v0.12.0: red rows and Call 112 are "I need help" (the
      // safety team's alarm); everything else is "I'm OK", only saved.
      final sending = reporter.report(
        tripId: submission.context.rideId,
        checkId: submission.checkId,
        trigger: submission.trigger,
        at: DateTime.now().toUtc(),
        answer: submission.alert
            ? RideCheckWireAnswer.needHelp
            : RideCheckWireAnswer.ok,
        details: submission.details,
      );
      resend?.follow(submission.checkId, sending);
      final sent = await sending;
      if (sent != null) await rideCheckKnown(submission.checkId);
      if (sent?.detailsStored == true) await _keepDetailsStored(submission);
      return RideCheckReceipt(
        checkId: submission.checkId,
        alertId: submission.alert && sent != null
            ? sent.incidentId ?? sent.checkId
            : null,
      );
    }
    final receipt = await _remote.postRideCheckAnswers(submission);
    final alertId = receipt.alertId;
    if (alertId != null) {
      // The event as it is now: a close saved while this was sent stays
      // resolved with its own answers.
      final now = _cache.events
          .where((event) => event.eventId == submission.checkId)
          .lastOrNull;
      if (now != null) {
        _cache.events = [
          for (final event in _cache.events)
            if (event.eventId != now.eventId) event,
          now.copyWith(payload: {...now.payload, 'alertId': alertId}),
        ];
        await _local.save(_cache);
      }
    }
    return receipt;
  }

  /// The server kept [submission]'s details. Not marked when the card was
  /// closed meanwhile: its last answers are still to be sent.
  Future<void> _keepDetailsStored(RideCheckSubmission submission) =>
      _updateCheck(
        submission.checkId,
        (event) => event.status == RideCheckStatus.resolved
            ? event
            : _with(event, 'detailsStored'),
      );

  /// [submission]'s answers on the trip's Ride check event on this device
  /// only (rider-u197: a close is saved at once, not after the sends queued
  /// before it).
  Future<void> keepRideCheckAnswers(RideCheckSubmission submission) async {
    await _ensure();
    // Signed out meanwhile: nothing of the rider is written back.
    if (_resend?.ended ?? false) return;
    RideCheckEvent? current;
    for (final event in _cache.events) {
      if (event.eventId == submission.checkId) current = event;
    }
    // A closed card's answers are final; an earlier send never reopens it.
    if (!submission.isFinal && current?.status == RideCheckStatus.resolved) {
      return;
    }
    final answers = [for (final a in submission.answers) a.toJson()];
    // Saved at Done already: what is left to send stays as it is.
    if (submission.isFinal &&
        current?.status == RideCheckStatus.resolved &&
        jsonEncode(current?.payload['answers']) == jsonEncode(answers)) {
      return;
    }
    final base =
        current ??
        RideCheckEvent(
          eventId: submission.checkId,
          rideId: submission.context.rideId,
          type: submission.trigger.eventType,
          at: submission.shownAt,
        );
    RideCheckEvent withAnswers(String? alertId) => base.copyWith(
      status: submission.isFinal
          ? RideCheckStatus.resolved
          : submission.answers.isEmpty
          ? base.status
          : RideCheckStatus.acknowledged,
      payload: {
        ...base.payload,
        'kind': rideCheckEventKind,
        'trigger': submission.trigger.wire,
        'reason': submission.reason.toJson(),
        'answers': answers,
        'answeredAt': DateTime.now().toUtc().toIso8601String(),
        if (alertId != null) 'alertId': alertId,
        // rider-u195: an alert was asked for. Kept on the device before
        // it is sent, so after a reload a failed alert is known as
        // failed (no alertId) rather than as no alert.
        if (submission.alert || base.payload['alertRequested'] == true)
          'alertRequested': true,
        if (_knownChecks.contains(submission.checkId))
          RideCheckUnsent.knownField: true,
        // On the phone until the server says it kept them.
        if (submission.isFinal && _resend != null)
          RideCheckUnsent.field: newRideCheckUnsent(
            at: _clock(),
            answer: submission.alert
                ? RideCheckWireAnswer.needHelp
                : RideCheckWireAnswer.ok,
            details: submission.details,
          ).toJson(),
        // Said again by the server once it kept these answers.
      }..remove('detailsStored'),
    );
    void keep(RideCheckEvent next) {
      _cache.events = [
        for (final event in _cache.events)
          if (event.eventId != next.eventId) event,
        next,
      ];
    }

    final existingAlert = base.payload['alertId'];
    keep(
      withAnswers(
        submission.alertId ?? (existingAlert is String ? existingAlert : null),
      ),
    );
    await _local.save(_cache);
    // The answer tells Movera of the check by itself.
    if (submission.isFinal) await _shownKept.update(submission.checkId, null);
  }

  /// RC5: a Ride check recording is kept on this device only. No server
  /// call is made for it, not even its metadata.
  Future<AudioRecording> initDeviceAudio(String rideId) async {
    await _ensure();
    final rec = AudioRecording(
      id: 'aud_${newRequestId()}',
      rideId: rideId,
      createdAt: DateTime.now().toUtc(),
      uploadStatus: AudioUploadStatus.localOnly,
      deviceOnly: true,
    );
    _cache.recordings = [..._cache.recordings, rec];
    await _local.save(_cache);
    return rec;
  }

  Future<AudioRecording> completeDeviceAudio(AudioRecording recording) async {
    await _ensure();
    final next = recording.copyWith(
      endedAt: recording.endedAt ?? DateTime.now().toUtc(),
      uploadStatus: AudioUploadStatus.localOnly,
    );
    _cache.recordings = [
      for (final item in _cache.recordings)
        if (item.id == next.id) next else item,
    ];
    await _local.save(_cache);
    return next;
  }

  /// rider-u207: the take is registered on this phone first, so the
  /// microphone starts offline too; the server is told best effort. Its
  /// confirmed recording (with the server's id) replaces the local entry,
  /// which used to stay behind with endedAt null.
  Future<AudioRecording> initAudio(String rideId) async {
    await _ensure();
    final rec = AudioRecording(
      id: 'aud_${newRequestId()}',
      rideId: rideId,
      createdAt: DateTime.now().toUtc(),
      uploadStatus: AudioUploadStatus.localOnly,
    );
    _cache.recordings = [..._cache.recordings, rec];
    await _local.save(_cache);
    try {
      final confirmed = await _remote.initAudio(rideId: rideId);
      _putRecording(rec.id, confirmed);
      await _local.save(_cache);
      return confirmed;
    } catch (error) {
      AppLog.warning(
        'safety.audio.init_unconfirmed',
        extra: {'error': '$error'},
      );
      return rec;
    }
  }

  /// Saves the finished take on this phone first, then tells the server.
  /// rider-u200: a failed server confirm used to undo the local save and
  /// throw SAVE_FAILED, leaving the captured file with no record of its
  /// path; the take is now kept here either way.
  Future<AudioRecording> completeAudio(AudioRecording recording) async {
    await _ensure();
    final local = recording.copyWith(
      endedAt: recording.endedAt ?? DateTime.now().toUtc(),
      uploadStatus: AudioUploadStatus.localOnly,
    );
    _putRecording(recording.id, local);
    await _local.save(_cache);
    try {
      final confirmed = await _remote.completeAudio(
        rideId: recording.rideId ?? '',
        recordingId: recording.id,
        durationMs: recording.durationMs,
      );
      // Completion confirms metadata, not the private file on this device.
      final next = confirmed.copyWith(
        localPath: recording.localPath,
        durationMs: recording.durationMs,
        endedAt: local.endedAt,
      );
      _putRecording(recording.id, next);
      await _local.save(_cache);
      return next;
    } catch (error) {
      AppLog.warning(
        'safety.audio.complete_unconfirmed',
        extra: {'error': '$error'},
      );
      return local;
    }
  }

  /// Replaces the recording kept as [id] with [next] (its id may differ).
  void _putRecording(String id, AudioRecording next) {
    final kept = [
      for (final item in _cache.recordings)
        if (item.id != next.id || item.id == id) item,
    ];
    final at = kept.indexWhere((item) => item.id == id);
    if (at < 0) {
      kept.add(next);
    } else {
      kept[at] = next;
    }
    _cache.recordings = kept;
  }

  Future<void> deleteAudio(AudioRecording recording) async {
    await _ensure();
    _cache.recordings = _cache.recordings
        .where((r) => r.id != recording.id)
        .toList();
    await _local.save(_cache);
    if (recording.rideId != null && !recording.deviceOnly) {
      await _remote.deleteAudio(
        rideId: recording.rideId!,
        recordingId: recording.id,
      );
    }
  }
}

/// [list] with [contact] in the place of its old row, or at the end when
/// the row was removed on another phone: what the rider saved is kept.
List<EmergencyContact> _withContact(
  List<EmergencyContact> list,
  EmergencyContact contact,
) => [
  for (final c in list) c.id == contact.id ? contact : c,
  if (!list.any((c) => c.id == contact.id)) contact,
];

class RidePinRepository {
  RidePinRepository({SafetyStore? store})
    : _store = store ?? SafetyStore.shared;
  final SafetyStore _store;
  RidePin current() => _store.pin;
  Future<RidePin> rotate({String? idempotencyKey}) =>
      _store.rotatePin(idempotencyKey: idempotencyKey);
}

class EmergencyContactsRepository {
  EmergencyContactsRepository({SafetyStore? store})
    : _store = store ?? SafetyStore.shared;
  final SafetyStore _store;
  List<EmergencyContact> listContacts() => _store.contacts;
  Future<EmergencyContact> createContact({
    required String name,
    required String phone,
    String relationship = 'Other',
    bool shareTrips = false,
    bool isEnabled = true,
    String? idempotencyKey,
  }) => _store.createContact(
    name: name,
    phone: phone,
    relationship: relationship,
    shareTrips: shareTrips,
    isEnabled: isEnabled,
    idempotencyKey: idempotencyKey,
  );
  Future<EmergencyContact> updateContact(EmergencyContact contact) =>
      _store.updateContact(contact);
  Future<void> deleteContact(String id) => _store.deleteContact(id);
  Future<List<EmergencyContact>> setPrimaryContact(String id) =>
      _store.setPrimary(id);
}

class TripShareRepository {
  TripShareRepository({SafetyStore? store})
    : _store = store ?? SafetyStore.shared;
  final SafetyStore _store;
  Future<TripShare> start(String rideId, {List<String>? contactIds}) =>
      _store.startShare(rideId, contactIds: contactIds);
  Future<TripShare?> get(String rideId) => _store.getShare(rideId);
  Future<void> stop(String rideId) => _store.stopShare(rideId);
}

class RideCheckRepository {
  RideCheckRepository({SafetyStore? store})
    : _store = store ?? SafetyStore.shared;
  final SafetyStore _store;
  RideCheckPolicy policy() => _store.rideCheck;
  List<RideCheckEvent> events() => _store.rideCheckEvents;
  Future<RideCheckPolicy> setEnabled(bool enabled) =>
      _store.patchRideCheck(enabled);
  Future<RideCheckEvent> post(RideCheckEvent event) => _store.postEvent(event);
  Future<RideCheckEvent> respond({
    required String rideId,
    required String eventId,
    required String action,
  }) => _store.respondEvent(rideId: rideId, eventId: eventId, action: action);
}

/// The Safety "server" of a build whose backend does not serve Safety
/// (movera-server today): no request is made, and each call fails with
/// [SafetyException] code `NOT_SERVED` and a message the rider can read.
class UnservedSafetyRemoteDataSource implements SafetyRemoteDataSource {
  const UnservedSafetyRemoteDataSource();

  static const code = 'NOT_SERVED';

  Future<T> _no<T>() =>
      Future<T>.error(SafetyException(code, L10n.current.safetyNotOnServer));

  @override
  Future<SafetyPreferences> getPreferences() => _no();
  @override
  Future<SafetyPreferences> patchPreferences(
    SafetyPreferences next, {
    String? idempotencyKey,
  }) => _no();
  @override
  Future<RidePin> getPin() => _no();
  @override
  Future<RidePin> rotatePin({String? idempotencyKey}) => _no();
  @override
  Future<List<EmergencyContact>> listContacts() => _no();
  @override
  Future<EmergencyContact> createContact(
    EmergencyContact contact, {
    String? idempotencyKey,
  }) => _no();
  @override
  Future<EmergencyContact> updateContact(EmergencyContact contact) => _no();
  @override
  Future<void> deleteContact(String id) => _no();
  @override
  Future<List<EmergencyContact>> setPrimary(String id) => _no();
  @override
  Future<TripShare> startShare(
    String rideId, {
    List<String>? contactIds,
    String? idempotencyKey,
  }) => _no();
  @override
  Future<TripShare?> getShare(String rideId) => _no();
  @override
  Future<TripShare> patchShare(String rideId, TripShare share) => _no();
  @override
  Future<void> stopShare(String rideId) => _no();
  @override
  Future<RideCheckPolicy> getRideCheck() => _no();
  @override
  Future<RideCheckPolicy> patchRideCheck(RideCheckPolicy policy) => _no();
  @override
  Future<RideCheckEvent> postSafetyEvent(
    RideCheckEvent event, {
    String? idempotencyKey,
  }) => _no();
  @override
  Future<List<RideCheckEvent>> listSafetyEvents(String rideId) => _no();
  @override
  Future<RideCheckEvent> respondSafetyEvent({
    required String rideId,
    required String eventId,
    required String action,
  }) => _no();
  @override
  Future<RideCheckReceipt> postRideCheckAnswers(
    RideCheckSubmission submission, {
    String? idempotencyKey,
  }) => _no();
  @override
  Future<AudioRecording> initAudio({
    required String rideId,
    String? idempotencyKey,
  }) => _no();
  @override
  Future<AudioRecording> completeAudio({
    required String rideId,
    required String recordingId,
    required int durationMs,
  }) => _no();
  @override
  Future<void> deleteAudio({
    required String rideId,
    required String recordingId,
  }) => _no();
}

/// BASE B13 (contract v0.18.26 §47, owner 2026-11-04 "Yes, same as
/// drivers"): on the contract wire the rider's emergency contacts live on the
/// server as one list (`GET|PUT /rider/emergency-contacts`); the other Safety
/// settings are still not on the server. Only name, phone and relation are
/// kept there; the phone keeps the rest (primary, share trips, on/off).
class ContractContactsRemoteDataSource extends UnservedSafetyRemoteDataSource {
  ContractContactsRemoteDataSource(this._api);

  final ApiClient _api;
  static const _path = '/api/v1/rider/emergency-contacts';
  static const _profilePath = '/api/v1/rider/profile';

  /// Contract v0.18.175 (contract.json#pinPerZone.riderChoice): the rider's
  /// own "PIN on all my rides", `Rider.safety.pinAlways` of
  /// `GET /rider/profile` (false when an older server sends none).
  Future<bool> getPinAlways() async {
    final rider = await _api.get(_profilePath);
    final safety = rider['safety'];
    return safety is Map && safety['pinAlways'] == true;
  }

  /// `PATCH /rider/profile { expectedVersion, safety: { pinAlways } }`;
  /// the version is read first, and a `409 version_mismatch` reads it again
  /// and sends once more. Returns what the server saved.
  Future<bool> setPinAlways(bool on) async {
    for (var attempt = 0; ; attempt++) {
      final version = (await _api.get(_profilePath))['version'];
      try {
        final saved = await _api.patch(
          _profilePath,
          body: {
            'expectedVersion': version,
            'safety': {'pinAlways': on},
          },
        );
        final safety = saved['safety'];
        return safety is Map ? safety['pinAlways'] == true : on;
      } on ApiError catch (error) {
        if (attempt == 0 && error.code == 'version_mismatch') continue;
        rethrow;
      }
    }
  }

  List<EmergencyContact> _known = const <EmergencyContact>[];

  /// The server's list was read (or first uploaded) in this session: only
  /// then is [_known] the server's list and may a change be sent.
  bool get contactsRead => _contactsRead;
  bool _contactsRead = false;

  Future<void> _readFirst() async {
    if (!_contactsRead) await syncContacts(const []);
  }

  /// The server's list; when the server never had one, [local] goes up once.
  Future<List<EmergencyContact>> syncContacts(
    List<EmergencyContact> local,
  ) async {
    final answer = await _api.get(_path);
    if (answer['updatedAt'] == null) {
      if (local.isNotEmpty) await _put(local);
      _contactsRead = true;
      return _known = local;
    }
    _known = merge(answer['items'], local);
    _contactsRead = true;
    return _known;
  }

  /// Server rows as contacts, keeping the phone's extra fields by number.
  static List<EmergencyContact> merge(
    Object? items,
    List<EmergencyContact> local,
  ) {
    final out = <EmergencyContact>[];
    if (items is! List) return out;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is! Map || item['name'] is! String || item['phone'] is! String) {
        continue;
      }
      final phone = item['phone'] as String;
      final mine = local.where((c) => c.phoneE164 == phone).firstOrNull;
      final relation = item['relation'];
      out.add(
        (mine ??
                EmergencyContact(
                  id: 'contact_$phone',
                  userId: '',
                  name: item['name'] as String,
                  phoneE164: phone,
                  isPrimary: i == 0,
                ))
            .copyWith(
              name: item['name'] as String,
              relationship: relation is String ? relation : null,
            ),
      );
    }
    return out;
  }

  static Map<String, String> itemOf(EmergencyContact c) => {
    'name': c.name.trim(),
    'phone': c.phoneE164.replaceAll(RegExp(r'[\s()-]'), ''),
    if (c.relationship.trim().isNotEmpty) 'relation': c.relationship.trim(),
  };

  static String _sharePath(String tripId) =>
      '/api/v1/rider/trips/${Uri.encodeComponent(tripId)}/share';

  /// `TripShareLink` / `TripShareItem` as the app's share.
  static TripShare _shareOf(Map<String, dynamic> json, String tripId) =>
      TripShare(
        shareId: json['shareId'] is String ? json['shareId'] as String : '',
        rideId: tripId,
        userId: '',
        startedAt: DateTime.tryParse('${json['createdAt'] ?? ''}'),
        expiresAt: DateTime.tryParse('${json['expiresAt'] ?? ''}'),
        url: json['url'] is String ? json['url'] as String : null,
        isActive: true,
      );

  /// Share my trip (contract v0.18.116 `contract.json#shareTrip`;
  /// movera-server shareRoutes.ts): makes the trip's live link (201
  /// `TripShareLink`). The same Idempotency-Key answers the same link.
  /// 403 `share_trip_off`, 409 `trip_not_live` / `too_many_shares` come
  /// back as [ApiError].
  @override
  Future<TripShare> startShare(
    String rideId, {
    List<String>? contactIds,
    String? idempotencyKey,
  }) async {
    final json = await _api.post(
      _sharePath(rideId),
      body: const <String, dynamic>{},
      idempotencyKey: idempotencyKey ?? newIdempotencyKey('share-trip'),
    );
    return _shareOf(json, rideId).copyWith(contactIds: contactIds);
  }

  /// The shareIds of the live links the last [getShare] listed.
  Set<String> liveShareIds = const {};

  /// The trip's live links (`TripShareList`, without their URLs): the
  /// newest one, or a share that is not live when there is none (the trip
  /// ended, or sharing stopped).
  @override
  Future<TripShare?> getShare(String rideId) async {
    final items = (await _api.get(_sharePath(rideId)))['items'];
    final live = items is List ? items.whereType<Map>().toList() : const [];
    liveShareIds = {
      for (final item in live)
        if (item['shareId'] is String) item['shareId'] as String,
    };
    if (live.isEmpty) {
      return TripShare(shareId: '', rideId: rideId, userId: '');
    }
    return _shareOf(Map<String, dynamic>.from(live.last), rideId);
  }

  /// "Stop sharing": every live link of the trip ends at once (204).
  @override
  Future<void> stopShare(String rideId) async {
    await _api.delete(
      _sharePath(rideId),
      idempotencyKey: newIdempotencyKey('share-trip-stop'),
    );
  }

  Future<void> _put(List<EmergencyContact> list) async {
    await _api.put(_path, body: {'items': list.map(itemOf).toList()});
    _known = list;
  }

  @override
  Future<List<EmergencyContact>> listContacts() async => syncContacts(_known);

  @override
  Future<EmergencyContact> createContact(
    EmergencyContact contact, {
    String? idempotencyKey,
  }) async {
    await _readFirst();
    await _put([..._known.where((c) => c.id != contact.id), contact]);
    return contact;
  }

  @override
  Future<EmergencyContact> updateContact(EmergencyContact contact) async {
    await _readFirst();
    await _put(_withContact(_known, contact));
    return contact;
  }

  @override
  Future<void> deleteContact(String id) async {
    await _readFirst();
    await _put(_known.where((c) => c.id != id).toList());
  }

  @override
  Future<List<EmergencyContact>> setPrimary(String id) async => [
    for (final c in _known) c.copyWith(isPrimary: c.id == id),
  ];
}
