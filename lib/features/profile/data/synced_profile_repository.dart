import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/domain/rider_profile_repository.dart';
import 'package:movera_rider/features/fee_payment/domain/fees_payable_by_card.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';

/// The profile the server knows (FLOW-7). The device copy stays as a cache
/// so screens read it synchronously. The server copy is read with
///
/// `GET /api/v1/rider/profile` → the contract's `Rider` (`firstName`,
/// `language`, `consents`, `version`); the device-only mock still answers
/// the older `{profile}` (null for a rider with none)
///
/// on [hydrate] (launch and sign-in) and before the first save, and every
/// save is sent as
///
/// `PATCH /api/v1/rider/profile` (contract `RiderProfileUpdate`)
/// `{expectedVersion, firstName, language, consents: {rideUpdates, emailUpdates, promotions}}`
/// with the `version` last read; a `409 version_mismatch` re-reads it and
/// sends once more.
///
/// PROPOSED, needs agreement with Driver, Admin and backend (contract C-12):
/// the driver app shows the rider's first name from it, and the consents are
/// the rider's marketing/notification choices.
///
/// rider-u148: nothing is sent until the server copy has been read, so an
/// empty device copy (after a sign-out, or on a new device) never blanks
/// the rider's name or resets their consents on the server. A blank name is
/// never sent. The fields the rider changed before the server copy was read
/// are kept on the device, marked [syncPending], laid over the server copy
/// once it arrives and sent then.
///
/// rider-fixrev3-3: the names of those fields are stored next to the device
/// copy (under [pendingKey]) so a change the server never received (the
/// read or the PATCH failed) is still laid over the server copy and sent
/// after a restart, instead of being silently reverted.
class SyncedProfileRepository
    implements RiderProfileRepository, ServerBackedRepository {
  SyncedProfileRepository({required ApiClient api, ProfileRepository? cache})
    : _api = api,
      _cache = cache ?? ProfileRepository();

  static const path = '/api/v1/rider/profile';

  final ApiClient _api;
  final ProfileRepository _cache;
  bool _syncPending = false;

  /// True once the server copy of this rider's profile has been read.
  bool _serverKnown = false;

  /// The server's `Rider.version`, sent back as `expectedVersion`.
  int _version = 1;

  /// The fields the rider changed that the server does not have yet.
  final Set<_Field> _changed = {};
  bool _pendingLoaded = false;

  /// Where the names of the fields in [_changed] are kept on the device.
  /// UserDataWipe removes it with the device copy at sign-out.
  String get pendingKey => '${_cache.storageKey}.pending';

  Future<void>? _reading;

  /// rider-fixrev3-1: bumped by [clearLocal] (sign-out). A server read
  /// started in an earlier session answers for a rider who is no longer
  /// signed in, so its answer is dropped.
  int _session = 0;

  /// Deep-fix 2026-11-02: the language the server's `Rider.language`
  /// holds (sv, fr, en), or null when the account has none yet.
  String? _accountLanguage;
  String? get accountLanguage => _accountLanguage;

  /// `Rider.appLanguage`: the language the server knows the app to show
  /// (sv, fr, en), null while it knows none. [_takesAppLanguage] is false
  /// until an answer carries the key: an older server is never sent it.
  String? _appLanguage;
  bool _takesAppLanguage = false;
  Future<void>? _reporting;

  /// The language the app shows now, null while it is only a guess (set by
  /// ProfileController). Every save of the profile names it too: the server
  /// takes a save that changes `language` without it for an older app's and
  /// forgets what was reported.
  String? Function()? shownLanguage;

  void _readAppLanguage(Map<dynamic, dynamic> rider) {
    if (!rider.containsKey('riderId')) return;
    _takesAppLanguage = rider.containsKey('appLanguage');
    final code = rider['appLanguage'];
    _appLanguage = code is String ? code : null;
  }

  /// Tells the server the language the app really shows, when it differs
  /// from `Rider.appLanguage`:
  ///
  /// `PATCH /api/v1/rider/profile` `{appLanguage}` alone
  ///
  /// without `expectedVersion`; the profile's version does not rise. One
  /// report at a time; [shownLanguage] is read again after it, so the last
  /// change stands. A failure is only logged: the next start or change tries
  /// again.
  Future<void> reportAppLanguage() {
    final running = _reporting;
    if (running != null) return running;
    late final Future<void> report;
    report = _reportAppLanguage().whenComplete(() {
      if (identical(_reporting, report)) _reporting = null;
    });
    return _reporting = report;
  }

  Future<void> _reportAppLanguage() async {
    final session = _session;
    String? failed;
    while (session == _session && _takesAppLanguage) {
      final code = shownLanguage?.call();
      if (code == null || code == _appLanguage || code == failed) return;
      if (!L10n.codes.contains(code)) return;
      try {
        final rider = await _api.patch(
          path,
          body: {'appLanguage': code},
          idempotencyKey: newIdempotencyKey('app-language'),
        );
        if (session != _session) return;
        _readAppLanguage(rider);
        if (_appLanguage != code) failed = code;
      } catch (error) {
        AppLog.warning(
          'profile.app_language_failed',
          extra: {'error': error.runtimeType.toString()},
        );
        failed = code;
      }
    }
  }

  /// True when the last saved profile has not reached the server yet.
  bool get syncPending => _syncPending;

  /// True once the server copy of this rider's profile has been read.
  bool get serverKnown => _serverKnown;

  @override
  RiderProfileData get current => _cache.current;

  @override
  String displayName() => _cache.displayName();

  @override
  Future<void> hydrateLocal() => _hydrateCache();

  @override
  Future<void> hydrate() async {
    await _hydrateCache();
    await _readServer();
    if (_syncPending && _serverKnown) await _resync();
  }

  /// Job 19 (D11): the block screen's read of the rider's level (back in
  /// the app, and every 60 s while it shows). Unlike [hydrate] it reads the
  /// server even when the profile is known, so a block that has ended opens
  /// the app. At most one read at a time (it joins one already on its way);
  /// a failed read changes nothing; unsaved changes are not sent (a blocked
  /// rider's write is refused, it would repeat every minute).
  Future<void> readLevel() {
    final pending = _reading;
    if (pending != null) return pending;
    late final Future<void> read;
    read = _fetch().whenComplete(() {
      if (identical(_reading, read)) _reading = null;
    });
    return _reading = read;
  }

  Future<void>? _resyncing;

  /// Sends the pending change once, however many hydrates are waiting on
  /// the same read (launch and sign-in).
  Future<void> _resync() =>
      _resyncing ??= _resyncOnce().whenComplete(() => _resyncing = null);

  Future<void> _resyncOnce() async {
    try {
      await _sync(_cache.current, rethrowRefusal: true);
    } on ApiError catch (error) {
      // rider-u150: a change the server refuses (left pending by an
      // earlier launch) would be refused again on every save. Drop it and
      // take the server copy instead.
      AppLog.warning('profile.sync_refused', extra: {'error': '$error'});
      _changed.clear();
      _syncPending = false;
      await _storePending();
      _serverKnown = false;
      await _readServer();
    }
  }

  @override
  void clearLocal() {
    RiderOutstanding.reset();
    FeesPayableByCard.reset();
    _cache.clearLocal();
    _syncPending = false;
    _serverKnown = false;
    _accountLanguage = null;
    _appLanguage = null;
    _takesAppLanguage = false;
    _reporting = null;
    _changed.clear();
    _pendingLoaded = false;
    // A read still in flight belongs to the signed-out rider: the next
    // hydrate starts its own.
    _session++;
    _reading = null;
  }

  /// rider-u150: throws the [ApiError] when the server refuses the
  /// profile itself (400/422, e.g. a name over 80 characters). The fields
  /// this save changed then go back to what they were, so the refused
  /// value is neither shown as saved nor sent again with every later save.
  @override
  Future<RiderProfileData> save(RiderProfileData next) async {
    final before = _cache.current;
    final pendingBefore = Set<_Field>.of(_changed);
    _changed.addAll(_Field.changedBetween(before, next));
    await _cache.save(next);
    await _storePending();
    await _readServer();
    if (_serverKnown) {
      try {
        await _sync(_cache.current, rethrowRefusal: true);
      } on ApiError {
        var restored = _cache.current;
        for (final field in _changed.difference(pendingBefore)) {
          restored = field.copy(from: before, to: restored);
        }
        _changed
          ..clear()
          ..addAll(pendingBefore);
        _syncPending = _changed.isNotEmpty;
        await _cache.save(restored);
        await _storePending();
        rethrow;
      }
    } else {
      _syncPending = true;
    }
    return _cache.current;
  }

  static Map<String, dynamic> body(
    RiderProfileData profile, {
    int expectedVersion = 1,
    String? appLanguage,
  }) => {
    'expectedVersion': expectedVersion,
    // rider-u148: a blank name is never sent over the one the server has.
    if (profile.name.trim().isNotEmpty) 'firstName': profile.name.trim(),
    'language': profile.language,
    if (appLanguage != null) 'appLanguage': appLanguage,
    'consents': {
      'rideUpdates': profile.rideUpdates,
      'emailUpdates': profile.emailUpdates,
      'promotions': profile.promotions,
    },
  };

  /// The device copy, with the fields not yet sent (from an earlier launch)
  /// marked so the server copy does not revert them.
  Future<void> _hydrateCache() async {
    await _cache.hydrate();
    if (_pendingLoaded) return;
    _pendingLoaded = true;
    try {
      final prefs = await PreferencesStore.load();
      final names = _Field.values.asNameMap();
      for (final name in prefs.getStringList(pendingKey) ?? const []) {
        final field = names[name];
        if (field != null) _changed.add(field);
      }
    } catch (error) {
      AppLog.warning('profile.pending_load_failed', extra: {'error': '$error'});
    }
    if (_changed.isNotEmpty) _syncPending = true;
  }

  Future<void> _storePending() async {
    try {
      final prefs = await PreferencesStore.load();
      if (_changed.isEmpty) {
        await prefs.remove(pendingKey);
      } else {
        await prefs.setStringList(pendingKey, [
          for (final field in _changed) field.name,
        ]);
      }
    } catch (error) {
      AppLog.warning('profile.pending_save_failed', extra: {'error': '$error'});
    }
  }

  /// Reads the server copy once per signed-in rider and makes it the cache,
  /// with the rider's not yet sent changes laid over it.
  Future<void> _readServer() {
    if (_serverKnown) return Future<void>.value();
    final pending = _reading;
    if (pending != null) return pending;
    late final Future<void> read;
    read = _fetch().whenComplete(() {
      if (identical(_reading, read)) _reading = null;
    });
    return _reading = read;
  }

  Future<void> _fetch() async {
    final session = _session;
    final Map<String, dynamic> response;
    try {
      response = await _api.get(path);
    } catch (error) {
      AppLog.warning('profile.read_failed', extra: {'error': '$error'});
      return;
    }
    if (session != _session) {
      AppLog.info('profile.read_dropped', extra: {'reason': 'signed_out'});
      return;
    }
    // The server answers the bare Rider; the device-only mock {profile}.
    final server = response.containsKey('riderId')
        ? response
        : response['profile'];
    if (server is Map) {
      // v0.18.7 (Q3): what the rider owes, per currency.
      RiderOutstanding.current.value = RiderOutstanding.fromRider(server);
      // v0.18.136 stripeFees.profile: the owed fees payable by card now.
      FeesPayableByCard.current.value = FeesPayableByCard.fromRider(server);
      // v0.18.43 §64 (fix job 10): the rider's level (warning / paused /
      // banned) from Rider.moderation.
      RiderModeration.current.value = RiderModeration.fromRider(server);
      _version = _versionOf(server) ?? _version;
      _readAppLanguage(server);
      final language = server['language'];
      _accountLanguage =
          language is String && L10n.codes.contains(language.trim())
          ? language.trim()
          : null;
      final local = _cache.current;
      var merged = _fromServer(local, Map<String, dynamic>.from(server));
      for (final field in _changed) {
        // A blank name never replaces the one the server has.
        if (field == _Field.name && local.name.trim().isEmpty) continue;
        merged = field.copy(from: local, to: merged);
      }
      await _cache.save(merged);
    }
    _serverKnown = true;
  }

  static int? _versionOf(Map<dynamic, dynamic> server) {
    final version = server['version'];
    return version is int && version >= 1 ? version : null;
  }

  static RiderProfileData _fromServer(
    RiderProfileData base,
    Map<String, dynamic> server,
  ) {
    final name = server['firstName'] ?? server['name'];
    final language = server['language'];
    final raw = server['consents'];
    final consents = raw is Map ? raw : const {};
    bool? flag(String key) {
      final value = consents[key];
      return value is bool ? value : null;
    }

    return base.copyWith(
      name: name is String ? name.trim() : null,
      language: language is String
          ? RiderProfileData.languageCode(language)
          : null,
      rideUpdates: flag('rideUpdates'),
      emailUpdates: flag('emailUpdates'),
      promotions: flag('promotions'),
    );
  }

  /// A network failure or a server error keeps the change to send later.
  /// With [rethrowRefusal], a refusal of the profile itself (400/422) is
  /// thrown instead: sending it again cannot succeed.
  Future<void> _sync(
    RiderProfileData profile, {
    bool rethrowRefusal = false,
  }) async {
    try {
      final Map<String, dynamic> saved;
      try {
        saved = await _patch(profile);
      } on ApiError catch (error) {
        if (error.statusCode != 409) rethrow;
        // Changed elsewhere since the last read: take the new version and
        // send the rider's change once more.
        final current = await _api.get(path);
        _version = _versionOf(current) ?? _version;
        final saved = await _patch(profile);
        _version = _versionOf(saved) ?? _version;
        _readAppLanguage(saved);
        _syncPending = false;
        _changed.clear();
        await _storePending();
        return;
      }
      _version = _versionOf(saved) ?? _version;
      _readAppLanguage(saved);
      _syncPending = false;
      _changed.clear();
      await _storePending();
    } on ApiError catch (error) {
      if (rethrowRefusal && _isRefusal(error)) rethrow;
      _syncPending = true;
      AppLog.warning('profile.sync_failed', extra: {'error': '$error'});
    } catch (error) {
      _syncPending = true;
      AppLog.warning('profile.sync_failed', extra: {'error': '$error'});
    }
  }

  Future<Map<String, dynamic>> _patch(RiderProfileData profile) => _api.patch(
    path,
    body: body(
      profile,
      expectedVersion: _version,
      appLanguage: _takesAppLanguage ? shownLanguage?.call() : null,
    ),
    idempotencyKey: newIdempotencyKey('profile'),
  );

  static bool _isRefusal(ApiError error) =>
      error.statusCode == 400 || error.statusCode == 422;
}

/// The profile fields the server holds.
enum _Field {
  name,
  language,
  rideUpdates,
  emailUpdates,
  promotions;

  static Iterable<_Field> changedBetween(
    RiderProfileData a,
    RiderProfileData b,
  ) => values.where((field) => field._read(a) != field._read(b));

  Object _read(RiderProfileData profile) => switch (this) {
    name => profile.name.trim(),
    language => profile.language,
    rideUpdates => profile.rideUpdates,
    emailUpdates => profile.emailUpdates,
    promotions => profile.promotions,
  };

  RiderProfileData copy({
    required RiderProfileData from,
    required RiderProfileData to,
  }) => switch (this) {
    name => to.copyWith(name: from.name),
    language => to.copyWith(language: from.language),
    rideUpdates => to.copyWith(rideUpdates: from.rideUpdates),
    emailUpdates => to.copyWith(emailUpdates: from.emailUpdates),
    promotions => to.copyWith(promotions: from.promotions),
  };
}
