import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/core/config/dont_match_again.dart';
import 'package:movera_rider/core/app_update/min_app_version.dart';
import 'package:movera_rider/core/config/driver_profile_settings.dart';
import 'package:movera_rider/core/config/emergency_numbers.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/realtime/stream_connected_rule.dart';
import 'package:movera_rider/core/realtime/quiet_cancel.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// The last good RiderAppConfig per zone, kept on the device as the raw
/// document so a start without network reads yesterday's settings.
abstract class RiderConfigCache {
  Future<Map<String, Object?>?> read(String zoneId);
  Future<void> write(String zoneId, Map<String, Object?> document);
}

class PrefsRiderConfigCache implements RiderConfigCache {
  const PrefsRiderConfigCache();

  static String keyOf(String zoneId) => 'movera_rider_config_v1_$zoneId';

  @override
  Future<Map<String, Object?>?> read(String zoneId) async {
    final prefs = await PreferencesStore.load();
    final raw = prefs.getString(keyOf(zoneId));
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, Object?>.from(decoded) : null;
  }

  @override
  Future<void> write(String zoneId, Map<String, Object?> document) async {
    final prefs = await PreferencesStore.load();
    await prefs.setString(keyOf(zoneId), jsonEncode(document));
  }
}

class MemoryRiderConfigCache implements RiderConfigCache {
  final Map<String, Map<String, Object?>> documents = {};

  @override
  Future<Map<String, Object?>?> read(String zoneId) async => documents[zoneId];

  @override
  Future<void> write(String zoneId, Map<String, Object?> document) async {
    documents[zoneId] = document;
  }
}

/// RiderAppConfig from the server (contract §6, owner 2026-10-27):
/// `GET /rider/config?zoneId` on start and whenever `config_published`
/// arrives on `/rider/config/stream`; the last good document per zone is
/// kept (memory and device) and an older or equal version is ignored. With
/// no server: the last document received, else the built-in seed. Never
/// throws to its callers.
class ApiRiderConfigRepository extends ChangeNotifier
    implements RiderConfigRepository {
  ApiRiderConfigRepository({
    required ApiClient api,
    RiderConfigCache? cache,
    String? homeZoneId,
    this.retryAfter = const Duration(seconds: 5),
    this.retryMax = const Duration(seconds: 60),
    math.Random? random,
  }) : _random = random ?? math.Random(),
       homeZoneId = homeZoneId ?? RiderZones.home.id,
       _api = api,
       _cache = cache ?? const PrefsRiderConfigCache();

  static const path = '/api/v1/rider/config';
  static const streamPath = '/api/v1/rider/config/stream';

  final ApiClient _api;
  final RiderConfigCache _cache;

  /// The zone [current] answers for until the rider's zone is known.
  String homeZoneId;
  final Duration retryAfter;

  /// Owner 2026-11-10: a refused stream waits [retryAfter] (5 s), then
  /// doubles each failure (10, 20, 40) up to [retryMax] (60 s), with a
  /// small random jitter (±10 %); a connected stream starts again at 5 s.
  /// R3 (owner 2026-11-13 "Yes, update rule", contract v0.18.83
  /// `realtime.connectedRule`): connected means the stream delivered an
  /// event or stayed up [streamConnectedAfter] (30 s); a 200 alone is not
  /// connected, so a stream the busy server ends right after it opened
  /// keeps backing off.
  final Duration retryMax;
  final math.Random _random;
  int _failures = 0;

  /// Resets the backoff once the open stream stayed up 30 s.
  Timer? _connectedTimer;

  /// The Retry-After of the last refused stream (429 / 503, at most 60 s).
  Duration? _refusedFor;

  /// The wait before the next reconnect (counts one more failure); never
  /// sooner than a Retry-After the server sent.
  Duration nextRetryWait() {
    final floor = _refusedFor;
    _refusedFor = null;
    final wait = _backoffWait();
    return floor != null && floor > wait ? floor : wait;
  }

  Duration _backoffWait() {
    final doubled = retryAfter * math.pow(2, math.min(_failures, 16)).toInt();
    _failures++;
    final capped = doubled > retryMax ? retryMax : doubled;
    final factor = 0.9 + 0.2 * _random.nextDouble();
    final ms = (capped.inMilliseconds * factor).round().clamp(
      retryAfter.inMilliseconds,
      retryMax.inMilliseconds,
    );
    return Duration(milliseconds: ms);
  }

  final Map<String, RiderAppConfig> _documents = {};

  /// R09 N3: the last server answer per zone (encoded), so a fresh read of
  /// an unchanged document does not notify listeners (the ride catalog
  /// would read again for nothing).
  final Map<String, String> _served = {};
  final Map<String, Future<RiderAppConfig?>> _inFlight = {};
  StreamSubscription<String>? _stream;
  Timer? _retry;
  String? _watching;
  bool _disposed = false;

  /// Every event of the stream, for the other documents published on it
  /// (contract v0.10.0: `config_published` with doc `content`).
  final List<void Function(Map<String, Object?> event)> eventTaps = [];

  /// E15: called after each successful stream connect except the first one
  /// of a [watch]. The server closes the stream when its LISTEN connection
  /// reconnects and `rider_trip_changed` hints sent during the gap are lost
  /// (no catch-up event), so listeners read their state again.
  final List<void Function()> reconnectTaps = [];

  bool _connectedOnce = false;

  /// v0.18.145 `loadCut.riderTripWatch`: told `true` when the stream is
  /// connected (R3: an event, or [streamConnectedAfter] up) and `false`
  /// when it ends, fails or stops; once per change.
  final List<void Function(bool up)> streamUpTaps = [];

  bool _up = false;

  void _setUp(bool up) {
    if (up == _up) return;
    _up = up;
    for (final tap in List.of(streamUpTaps)) {
      tap(up);
    }
  }

  /// Rule D: on a live build the stand-in offers pay in car only.
  static RiderAppConfig _seed(String zoneId) =>
      SeedRiderConfigRepository.unservedFor(zoneId);

  @override
  Future<RiderAppConfig> current() => forZone(homeZoneId);

  /// True when [config] is a document the server sent (now or kept on the
  /// device), not the built-in seed.
  bool isServerDocument(RiderAppConfig config) =>
      _documents.values.any((known) => identical(known, config));

  /// The zone [config] was sent for by the server; null when it is the
  /// built-in stand-in, or a document that names another zone.
  String? servedZoneIdOf(RiderAppConfig config) {
    final id = config.zoneId;
    return id.isNotEmpty && identical(_documents[id], config) ? id : null;
  }

  /// L-a R1/R3 (owner Q5 A): [current], but on a live build
  /// ([LiveDataOnly]) only a document the server sent: the built-in seed
  /// (sample prices and fees) throws a [StateError] instead. The demo gets
  /// [current] as before.
  Future<RiderAppConfig> currentServed() async {
    final config = await current();
    if (LiveDataOnly.on && !isServerDocument(config)) {
      throw StateError('rider config not loaded');
    }
    return config;
  }

  @override
  Future<RiderAppConfig> forZone(String zoneId) async {
    final known = _documents[zoneId];
    if (known != null) return known;
    return await refresh(zoneId) ?? await _fallback(zoneId);
  }

  /// Asks the server for [zoneId]'s document. Returns the document kept for
  /// the zone after the answer, or null when the server could not be read.
  Future<RiderAppConfig?> refresh(String zoneId) {
    return _inFlight[zoneId] ??= _fetch(zoneId).whenComplete(() {
      // A block, not an arrow: remove() returns this future itself.
      _inFlight.remove(zoneId);
    });
  }

  Future<RiderAppConfig?> _fetch(String zoneId) async {
    try {
      final raw = await _api.get('$path?zoneId=${Uri.encodeComponent(zoneId)}');
      final parsed = RiderAppConfig.fromJson(raw, fallback: _seed(zoneId));
      if (parsed == null) throw const FormatException('not a RiderAppConfig');
      // v0.18.43 §64 (fix job 10): the 1-star "don't match again" tick.
      DontMatchAgain.current = DontMatchAgain.fromJson(raw['dontMatchAgain']);
      // v0.18.155: the zone's driver profile and written reviews switches.
      DriverProfileSettings.current = DriverProfileSettings.fromJson(
        raw['driverProfile'],
      );
      // v0.18.192: the searching sheet cards (also used after accept).
      SearchingSheetSettings.current = parsed.searchingSheet;
      // v0.18.57 §79: the country's emergency numbers, kept offline.
      await EmergencyNumbers.accept(raw['emergencyNumbers']);
      // G7 live fix: the served document of the same version may differ
      // (the server copies the zone's driver document settings, e.g.
      // `routeChange`, and live prices into it without a new rider
      // version), so a fresh read replaces an equal version.
      final encoded = jsonEncode(raw);
      final known = _documents[zoneId];
      if (known != null &&
          known.version == parsed.version &&
          _served[zoneId] == encoded) {
        return known;
      }
      _keep(zoneId, parsed, replaceEqual: true);
      if (_documents[zoneId] == parsed) {
        // v0.18.154 P16c (contract.json#appUpdate): the zone's minimum app
        // version and store links of the document now in use.
        _appUpdate[zoneId] = raw['appUpdate'];
        _applyMinVersion(fresh: zoneId == activeZoneId);
        _served[zoneId] = encoded;
        try {
          await _cache.write(zoneId, Map<String, Object?>.from(raw));
        } catch (error) {
          AppLog.warning(
            'rider_config.cache_write_failed',
            extra: {'error': error.toString()},
          );
        }
      }
      return _documents[zoneId];
    } catch (error) {
      // v0.18.2 auth.beforeSignIn: no session is not an error worth a
      // report; the kept or built-in document stands in.
      if (!_isUnauthorized(error)) {
        AppLog.warning(
          'rider_config.fetch_failed',
          extra: {'zoneId': zoneId, 'error': error.toString()},
        );
      }
      return null;
    }
  }

  /// Keeps [next] unless the zone already has the same or a newer version.
  /// With [replaceEqual] (a fresh server read) an equal version replaces
  /// the kept one too.
  void _keep(String zoneId, RiderAppConfig next, {bool replaceEqual = false}) {
    final known = _documents[zoneId];
    if (known != null &&
        (known.version > next.version ||
            (known.version == next.version && !replaceEqual))) {
      return;
    }
    _documents[zoneId] = next;
    _applyFeatures();
    if (!_disposed) notifyListeners();
  }

  /// v0.18.154 P16c: each zone's `appUpdate` as the server sent it.
  final Map<String, Object?> _appUpdate = {};

  /// v0.18.154 P16c: the rule of the zone the app follows ([activeZoneId]).
  void _applyMinVersion({bool fresh = false}) {
    final zone = activeZoneId;
    if (_appUpdate.containsKey(zone)) {
      MinAppVersion.accept(_appUpdate[zone], fresh: fresh);
    }
  }

  /// The zone whose switches the app follows: the watched one, else home.
  String get activeZoneId => _watching ?? homeZoneId;

  /// Owner 2026-11-10 (R10 #4): the app follows the server's feature
  /// switches of the zone in use ([ServerFeatures]); none until that
  /// zone's document has been read.
  void _applyFeatures() {
    final document = _documents[activeZoneId];
    if (document == null) {
      ServerFeatures.clear();
    } else {
      ServerFeatures.apply(document.features);
    }
    _applyMinVersion();
  }

  Future<RiderAppConfig> _fallback(String zoneId) async {
    try {
      final cached = await _cache.read(zoneId);
      final parsed = RiderAppConfig.fromJson(cached, fallback: _seed(zoneId));
      if (parsed != null) {
        _keep(zoneId, parsed);
        // v0.18.154 P16c: the kept document's minimum, offline too.
        if (_documents[zoneId] == parsed && cached != null) {
          _appUpdate[zoneId] = cached['appUpdate'];
          _applyMinVersion();
        }
        return _documents[zoneId]!;
      }
    } catch (error) {
      AppLog.warning(
        'rider_config.cache_read_failed',
        extra: {'error': error.toString()},
      );
    }
    return _seed(zoneId);
  }

  /// Listens to `config_published` for [zoneId] and fetches the document on
  /// each one with a newer version; reconnects after [retryAfter] when the
  /// stream ends or fails. A second call moves the watch to the new zone.
  Future<void> watch(String zoneId) async {
    if (_watching == zoneId && (_stream != null || _openingFor(zoneId))) {
      return;
    }
    await _stopStream();
    _watching = zoneId;
    _asked = zoneId;
    _applyFeatures();
    _renewTried = false;
    _connectedOnce = false;
    unawaited(refresh(zoneId));
    await _connect(zoneId);
  }

  /// Fable stream step 1: bumped whenever the stream in use is dropped or
  /// replaced (stop, dispose, reconnect, 401, resume). An open, a stream or
  /// a callback of an older generation does nothing.
  int _connectGeneration = 0;

  /// Single-flight: the open in progress, its zone and its generation.
  Future<void>? _opening;
  String? _openingZone;
  int _openingGeneration = -1;

  bool _openingFor(String zoneId) =>
      _opening != null &&
      _openingZone == zoneId &&
      _openingGeneration == _connectGeneration;

  Future<void> _connect(String zoneId) {
    if (_disposed || _watching != zoneId) return Future<void>.value();
    if (_openingFor(zoneId)) return _opening!;
    final generation = _connectGeneration;
    late final Future<void> opening;
    opening = _open(zoneId, generation).whenComplete(() {
      if (identical(_opening, opening)) {
        _opening = null;
        _openingZone = null;
      }
    });
    _opening = opening;
    _openingZone = zoneId;
    _openingGeneration = generation;
    return opening;
  }

  bool _current(int generation, String zoneId) =>
      generation == _connectGeneration && !_disposed && _watching == zoneId;

  Future<void> _open(String zoneId, int generation) async {
    try {
      final lines = await _api.openEventStream(
        '$streamPath?zoneId=${Uri.encodeComponent(zoneId)}',
        lastEventId: _documents[zoneId]?.version.toString(),
      );
      if (!_current(generation, zoneId)) {
        // Stopped, moved or disposed while opening: close it, touch nothing.
        unawaited(lines.listen((_) {}).cancelQuietly());
        return;
      }
      _renewTried = false;
      // R3: the 200 alone is not connected; an event or 30 s up is.
      _connectedTimer?.cancel();
      _connectedTimer = Timer(streamConnectedAfter, () {
        _failures = 0;
        _setUp(true);
      });
      if (_connectedOnce) {
        for (final tap in List.of(reconnectTaps)) {
          tap();
        }
      }
      _connectedOnce = true;
      final events = ConfigEventParser();
      // Never overwrite a live subscription.
      final previous = _stream;
      _stream = null;
      if (previous != null) unawaited(previous.cancelQuietly());
      _stream = lines.listen(
        (line) {
          if (generation != _connectGeneration) return;
          final data = events.add(line);
          if (data == null) return;
          // A real event: the stream is connected (R3).
          _failures = 0;
          _setUp(true);
          for (final tap in List.of(eventTaps)) {
            tap(data);
          }
          // Content and zones have their own reads (RiderContentController,
          // RiderZonesController).
          if (data['doc'] == 'content' || data['doc'] == 'zones') return;
          final version = data['version'];
          final known = _documents[zoneId]?.version ?? 0;
          if (data['kind'] == 'config_published' &&
              (version is! int || version > known)) {
            unawaited(refresh(zoneId));
          }
        },
        onDone: () {
          if (generation == _connectGeneration) _reconnect(zoneId);
        },
        onError: (Object _) {
          if (generation == _connectGeneration) _reconnect(zoneId);
        },
        cancelOnError: true,
      );
    } catch (error) {
      if (generation != _connectGeneration) return;
      if (_isUnauthorized(error)) {
        await _afterUnauthorized(zoneId);
        return;
      }
      AppLog.warning(
        'rider_config.stream_failed',
        extra: {'error': error.toString()},
      );
      _refusedFor = streamRetryAfter(error);
      _reconnect(zoneId);
    }
  }

  static bool _isUnauthorized(Object error) =>
      error is ApiError && error.isUnauthorized;

  /// v0.18.2 `auth.beforeSignIn`: a 401 is never retried in a loop. The
  /// document is read once (that call can renew an expired access token);
  /// when it is read, the stream connects once more, else the watch stops
  /// until [watch] is called again after sign-in.
  Future<void> _afterUnauthorized(String zoneId) async {
    _connectGeneration++;
    _stream = null;
    _setUp(false);
    if (_disposed || _watching != zoneId) return;
    if (!_renewTried) {
      _renewTried = true;
      if (await refresh(zoneId) != null) {
        await _connect(zoneId);
        return;
      }
    }
    if (_watching == zoneId) _watching = null;
  }

  bool _renewTried = false;

  /// The zone [watch] was last asked for (kept when a 401 stops the watch).
  String? _asked;

  /// D2 (R11-23): the app came back to the front. A socket left open in the
  /// background may be dead without an error, so the stream is opened again
  /// and the document read again. A reconnect already waiting keeps its
  /// backoff wait; a watch stopped by a 401 starts once more (the session
  /// may have been renewed meanwhile).
  Future<void> resumeWatch() async {
    final zoneId = _watching ?? _asked;
    if (_disposed || zoneId == null) return;
    if (_retry?.isActive ?? false) return;
    if (_watching == null) return watch(zoneId);
    if (_openingFor(zoneId)) {
      // An open is already on its way: only read the document again.
      unawaited(refresh(zoneId));
      return;
    }
    // Not awaited: cancelling a dead socket may never complete.
    final old = _stream;
    if (old != null) {
      _connectGeneration++;
      _stream = null;
      _setUp(false);
      unawaited(old.cancelQuietly());
    }
    unawaited(refresh(zoneId));
    await _connect(zoneId);
  }

  void _reconnect(String zoneId) {
    _connectGeneration++;
    _stream = null;
    _setUp(false);
    _connectedTimer?.cancel();
    _connectedTimer = null;
    if (_disposed || _watching != zoneId) return;
    _retry?.cancel();
    _retry = Timer(nextRetryWait(), () {
      // Whatever was published while the stream was down comes first.
      unawaited(refresh(zoneId));
      unawaited(_connect(zoneId));
    });
  }

  Future<void> _stopStream() async {
    _connectGeneration++;
    _retry?.cancel();
    _retry = null;
    _connectedTimer?.cancel();
    _connectedTimer = null;
    final stream = _stream;
    _stream = null;
    _setUp(false);
    await stream?.cancelQuietly();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectGeneration++;
    _watching = null;
    unawaited(_stopStream());
    super.dispose();
  }
}

/// Server-Sent Events: lines in, each event's JSON `data` out (one per
/// blank line). Comments and other fields are skipped.
class ConfigEventParser {
  final StringBuffer _data = StringBuffer();

  /// The event that [line] completes, or null.
  Map<String, Object?>? add(String line) {
    if (line.isEmpty) {
      final text = _data.toString();
      _data.clear();
      if (text.isEmpty) return null;
      try {
        final decoded = jsonDecode(text);
        return decoded is Map ? Map<String, Object?>.from(decoded) : null;
      } on FormatException {
        return null;
      }
    }
    if (line.startsWith('data:')) {
      if (_data.isNotEmpty) _data.write('\n');
      _data.write(line.substring(5).trimLeft());
    }
    return null;
  }
}
