import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/observability/app_in_front.dart';

/// Contract v0.18.193 (`contract.json#diagnosticTrace`; owner 2026-11-29
/// "Could u add log in different area all kind to find bugs? Also for all
/// ride lifecycle both app and all screens and functionalities", "I want bug
/// log for each functionality of both apps"): the diagnostic trace, the bug
/// log. The app keeps the last [TraceLog.bufferSize] safe events (in memory
/// and in one small file) and sends them through the crash outbox as kind
/// `trace` on an error, on a suspicious event and while the admin turned
/// tracing on for this person. Nothing is ever shown in the app.
///
/// This file is the same in the driver and the rider app (no package
/// import), so both apps keep one set of rules.
class TraceEvent {
  const TraceEvent(this.t, this.m, this.a, this.n, this.f);

  /// Wall-clock time (UTC).
  final DateTime t;

  /// Monotonic milliseconds since the app process started.
  final int m;
  final String a;
  final String n;
  final Map<String, Object> f;

  Map<String, Object?> toJson() => {
    't': t.toUtc().toIso8601String(),
    'm': m,
    'a': a,
    'n': n,
    if (f.isNotEmpty) 'f': f,
  };

  static TraceEvent? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final t = DateTime.tryParse('${raw['t']}');
    final m = raw['m'];
    final a = raw['a'];
    final n = raw['n'];
    if (t == null || m is! int || a is! String || n is! String) return null;
    final fields = raw['f'];
    return TraceScrub.event(
      a,
      n,
      fields is Map ? Map<String, Object?>.from(fields) : const {},
      at: t,
      m: m,
    );
  }
}

/// The privacy allow-list (contract.json#diagnosticTrace.privacy, fields,
/// tokenPattern): known areas and names only, known field keys only, values
/// that are booleans, small integers or short tokens. E-mails, phone
/// numbers, coordinates and free text are dropped; ids are hashed.
abstract final class TraceScrub {
  static const areas = <String, Set<String>>{
    'app': {
      'start',
      'resumed',
      'inactive',
      'hidden',
      'paused',
      'detached',
      'restored',
      'killed_last_run',
    },
    'screen': {'shown', 'popped'},
    'action': {'tap'},
    'online': {
      'go_online_tap',
      'going_online',
      'online',
      'go_offline_tap',
      'offline',
      'radar_on',
      'radar_off',
      'next_trips_on',
      'next_trips_off',
    },
    'sound': {'play', 'loop', 'stop', 'prime', 'player_state'},
    'push': {'received', 'opened'},
    'realtime': {'event', 'connected', 'disconnected'},
    'ride': {
      'quote',
      'book',
      'search',
      'offer_shown',
      'accept',
      'decline',
      'arrived',
      'pin',
      'start',
      'stop',
      'end',
      'pay_in_car',
      'rating',
      'cancel',
      'upgrade',
      'raise_price',
      'no_show',
      'scheduled',
      'status',
    },
    'net': {'call', 'error'},
    'perm': {'permission', 'location', 'connectivity'},
    'trace': {'suspicious', 'sent'},
  };

  static const fieldKeys = {
    'source',
    'route',
    'method',
    'status',
    'ms',
    'file',
    'caller',
    'state',
    'kind',
    'sound',
    'by',
    'reasonCode',
    'category',
    'count',
    'index',
    'granted',
    'on',
    'type',
    'tripId',
    'offerId',
    'result',
    'code',
    'sinceResumeMs',
    'app',
  };

  static const hashedKeys = {'tripId', 'offerId'};
  static const maxFields = 8;
  static final _token = RegExp(r'^[A-Za-z0-9_.:/-]{1,48}$');
  static final _hashed = RegExp(r'^h:[0-9a-f]{8}$');
  static final _phoneLike = RegExp(r'^[+\d\s().-]+$');
  static final _coordinate = RegExp(r'^-?\d{1,3}\.\d{4,}$');

  /// h: + the first 8 hex of sha-256 (the server uses the same).
  static String hash(String value) =>
      'h:${sha256.convert(utf8.encode(value)).toString().substring(0, 8)}';

  /// A URL or path as a route template: no scheme, host or query; a segment
  /// with a digit (6+ characters), all digits, or an id with `_` (8+
  /// characters) becomes `:id`.
  static String routeTemplate(String raw) {
    var path = raw.replaceFirst(RegExp(r'^[a-zA-Z]+://[^/]+'), '');
    path = path.split('?').first.split('#').first;
    final out = path
        .split('/')
        .map(
          (seg) =>
              RegExp(r'^\d+$').hasMatch(seg) ||
                  (seg.length >= 6 && RegExp(r'\d').hasMatch(seg)) ||
                  (seg.length >= 8 && seg.contains('_'))
              ? ':id'
              : seg,
        )
        .join('/');
    return out.length > 48 ? out.substring(0, 48) : out;
  }

  /// True when [value] may not be kept.
  static bool unsafe(String value) {
    if (value.contains('@')) return true;
    final digits = value.replaceAll(RegExp(r'\D'), '').length;
    if (_phoneLike.hasMatch(value) && digits >= 8 && digits <= 15) return true;
    if (_coordinate.hasMatch(value)) return true;
    return !_token.hasMatch(value);
  }

  static Map<String, Object> fields(Map<String, Object?> raw) {
    final out = <String, Object>{};
    for (final entry in raw.entries) {
      if (out.length >= maxFields) break;
      final key = entry.key;
      final value = entry.value;
      if (!fieldKeys.contains(key) || value == null) continue;
      if (value is bool) {
        out[key] = value;
      } else if (value is int) {
        if (value.abs() < 10000000) out[key] = value;
      } else if (value is String) {
        if (hashedKeys.contains(key)) {
          if (_hashed.hasMatch(value)) {
            out[key] = value;
          } else if (!unsafe(value)) {
            out[key] = hash(value);
          }
          continue;
        }
        // A route never holds a space, a comma or an @ (an address or e-mail
        // typed somewhere); such a value is dropped whole.
        if (key == 'route' && RegExp(r'[\s,@]').hasMatch(value)) continue;
        final v = key == 'route' ? routeTemplate(value) : value;
        if (!unsafe(v)) out[key] = v;
      }
    }
    return out;
  }

  /// One event through the allow-list; null = dropped.
  static TraceEvent? event(
    String area,
    String name,
    Map<String, Object?> raw, {
    required DateTime at,
    required int m,
  }) {
    final names = areas[area];
    if (names == null || !names.contains(name)) return null;
    return TraceEvent(at, m < 0 ? 0 : m, area, name, fields(raw));
  }
}

/// The ride step a network call is (contract.json#diagnosticTrace.areas.ride):
/// the full ride lifecycle comes from the calls the app makes. Null = not a
/// ride step.
String? rideStepFor(String method, String template) {
  final m = method.toUpperCase();
  if (m == 'GET') return null;
  final p = template.replaceFirst(RegExp(r'^/api/v\d+'), '');
  if (m == 'POST' && p == '/quotes') return 'quote';
  if (m == 'POST' && p == '/trips') return 'book';
  const ends = <String, String>{
    '/cancel': 'cancel',
    '/cancel-reason': 'cancel',
    '/raise-price': 'raise_price',
    '/keep-waiting': 'search',
    '/accept': 'accept',
    '/decline': 'decline',
    '/arrive': 'arrived',
    '/pin/verify': 'pin',
    '/board': 'start',
    '/start': 'start',
    '/leave': 'stop',
    '/complete': 'end',
    '/end-early': 'end',
    '/no-show': 'no_show',
    '/rating': 'rating',
    '/upgrade': 'upgrade',
    '/reschedule': 'scheduled',
    '/release': 'scheduled',
    '/keep': 'scheduled',
    '/head-to-pickup': 'status',
  };
  if (p.contains('/stops/') && p.endsWith('/arrive')) return 'stop';
  if (p.startsWith('/driver/reservations/')) {
    return p.endsWith('/start') ? 'start' : 'scheduled';
  }
  for (final e in ends.entries) {
    if (p.endsWith(e.key)) return e.value;
  }
  return null;
}

/// The "sound without tap" detector (contract.json#diagnosticTrace.triggers
/// .suspicious; the driver bug of 2026-11-29, Rules
/// audits/radar-audit-2026-11-29.md): the radar_on sound within
/// [windowMs] of app `resumed` with no go-online tap in that window.
class SuspiciousSoundDetector {
  SuspiciousSoundDetector({this.windowMs = 5000});

  final int windowMs;
  int? _resumedAt;
  int? _tapAt;

  /// Feeds one event; returns the detail (`radar_on_no_tap`) when it is
  /// suspicious, else null.
  String? check(TraceEvent e) {
    if (e.a == 'app' && e.n == 'resumed') {
      _resumedAt = e.m;
      _lastResumedAt = e.m;
      _tapAt = null;
      return null;
    }
    if (e.a == 'online' && e.n == 'go_online_tap') {
      _tapAt = e.m;
      return null;
    }
    if (e.a == 'sound' && (e.n == 'play' || e.n == 'player_state')) {
      final file = '${e.f['file'] ?? ''}';
      if (!file.contains('radar_on')) return null;
      if (e.n == 'player_state' && e.f['state'] != 'playing') return null;
      final resumed = _resumedAt;
      if (resumed == null) return null;
      final since = e.m - resumed;
      if (since < 0 || since > windowMs) return null;
      final tap = _tapAt;
      if (tap != null && tap >= resumed && tap <= e.m) return null;
      // Once per resume (the same play is seen as a request and a state).
      _resumedAt = null;
      return 'radar_on_no_tap';
    }
    return null;
  }

  int? _lastResumedAt;

  /// How long after the last resume [e] came.
  int? sinceResume(TraceEvent e) =>
      _lastResumedAt == null ? null : e.m - _lastResumedAt!;
}

/// The per-person switch the server gave (GET /telemetry/trace-switch).
class TraceSwitch {
  const TraceSwitch({
    this.enabled = true,
    this.on = false,
    this.until,
    this.everyMinutes = 10,
  });

  final bool enabled;
  final bool on;
  final DateTime? until;
  final int everyMinutes;

  static TraceSwitch fromJson(Object? raw) {
    if (raw is! Map) return const TraceSwitch();
    final every = raw['everyMinutes'];
    return TraceSwitch(
      enabled: raw['enabled'] != false,
      on: raw['on'] == true,
      until: raw['until'] is String
          ? DateTime.tryParse(raw['until']! as String)
          : null,
      everyMinutes: every is int && every >= 1 && every <= 60 ? every : 10,
    );
  }

  bool onAt(DateTime now) =>
      enabled && on && (until == null || until!.isAfter(now));
}

/// v0.18.201 (`contract.json#sentryTest.netErrors`): a failed call (route
/// template, status or result, the caught error).
typedef NetErrorHook =
    void Function(String method, String route, Object? status, Object? error);

/// The ring buffer, the triggers and the rate limit.
class TraceLog {
  TraceLog({
    DateTime Function()? clock,
    int Function()? monotonic,
    this.bufferSize = 300,
    this.maxBodyBytes = 49152,
  }) : _clock = clock ?? DateTime.now,
       _monotonic = monotonic ?? _processMs;

  static final Stopwatch _process = Stopwatch()..start();
  static int _processMs() => _process.elapsedMilliseconds;

  /// The app's one trace (every hook writes here).
  static TraceLog instance = TraceLog();

  static const fileName = 'movera_trace.json';

  final DateTime Function() _clock;
  final int Function() _monotonic;
  final int bufferSize;
  final int maxBodyBytes;
  final ListQueue<TraceEvent> _items = ListQueue<TraceEvent>();
  final SuspiciousSoundDetector detector = SuspiciousSoundDetector();

  /// Who sends a trace body (the crash sink's [sendTrace]); null = no
  /// sending (demo, tests, before start).
  void Function(Map<String, Object?> body)? sender;

  /// `driver` or `rider`.
  String app = 'driver';
  String? platform;
  String? appVersion;

  TraceSwitch traceSwitch = const TraceSwitch();

  void Function(String name, String text)? _write;
  Timer? _saveTimer;
  Timer? _everyTimer;
  DateTime? _lastSent;
  final List<DateTime> _sentHour = [];
  bool _skipUsed = false;

  List<TraceEvent> get events => List.unmodifiable(_items);

  /// Keeps the trace in a file too; the events the last run left come back
  /// first (so a trace after a kill still has them).
  void attachFile(
    String? Function(String name) read,
    void Function(String name, String text) write,
  ) {
    _write = write;
    try {
      final raw = read(fileName);
      if (raw == null) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      final old = [
        for (final item in list)
          if (TraceEvent.fromJson(item) case final e?) e,
      ];
      _items
        ..clear()
        ..addAll(
          old.length > bufferSize ? old.sublist(old.length - bufferSize) : old,
        );
    } catch (_) {
      // Never shown and never fatal.
    }
  }

  /// Records one event (dropped when the allow-list refuses it).
  void record(
    String area,
    String name, [
    Map<String, Object?> fields = const {},
  ]) {
    try {
      final e = TraceScrub.event(
        area,
        name,
        fields,
        at: _clock(),
        m: _monotonic(),
      );
      if (e == null) return;
      _add(e);
      final suspicious = detector.check(e);
      if (suspicious != null) {
        _add(
          TraceEvent(e.t, e.m, 'trace', 'suspicious', {
            'kind': suspicious,
            if (detector.sinceResume(e) case final since?)
              'sinceResumeMs': since,
          }),
        );
        send('suspicious', detail: suspicious);
      }
      if (area == 'app') _lifecycle(name);
    } catch (_) {
      // A trace must never crash the app.
    }
  }

  void _add(TraceEvent e) {
    _items.addLast(e);
    while (_items.length > bufferSize) {
      _items.removeFirst();
    }
    _saveSoon();
  }

  void _saveSoon() {
    if (_write == null || _saveTimer != null) return;
    _saveTimer = Timer(const Duration(seconds: 2), () {
      _saveTimer = null;
      save();
    });
  }

  void save() {
    try {
      _write?.call(fileName, jsonEncode([for (final e in _items) e.toJson()]));
    } catch (_) {
      // Never shown and never fatal.
    }
  }

  void _lifecycle(String name) {
    if (name == 'paused' || name == 'hidden' || name == 'detached') {
      _saveTimer?.cancel();
      _saveTimer = null;
      save();
      if (traceSwitch.onAt(_clock())) send('switch', detail: 'background');
    }
  }

  // ---- shorthands for the hooks

  void lifecycle(String state) => record('app', state);
  void screen(String? route) {
    if (route != null && route.isNotEmpty) {
      record('screen', 'shown', {'route': route});
    }
  }

  void action(String name) => record('action', 'tap', {'type': name});
  void online(String name, String source) =>
      record('online', name, {'source': source});
  void sound(String name, String file, {String? caller, String? state}) =>
      record('sound', name, {
        'file': file.split('/').last,
        'caller': ?caller,
        'state': ?state,
      });
  void push(String name, {String? type, String? sound}) =>
      record('push', name, {'type': ?type, 'sound': ?sound});
  void realtime(String type) => record('realtime', 'event', {'type': type});

  /// v0.18.201 (`contract.json#sentryTest.netErrors`): called for every
  /// failed call with the route template (never the raw URL) and the caught
  /// error; the Sentry network-error reporter when it is set, else nothing.
  NetErrorHook? netErrorHook;

  /// A network call: method, route template, status, ms; a ride step too.
  void net(String method, String url, Object? status, int ms, {Object? error}) {
    final route = TraceScrub.routeTemplate(url);
    final failed = status is! int || status >= 400;
    if (failed) {
      try {
        netErrorHook?.call(method, route, status, error);
      } catch (_) {
        // The bug log never fails because of Sentry.
      }
    }
    record('net', failed ? 'error' : 'call', {
      'method': method.toUpperCase(),
      'route': route,
      'status': status is int ? status : null,
      'result': status is String ? status : null,
      'ms': ms,
    });
    final step = rideStepFor(method, route);
    if (step != null) {
      record('ride', step, {
        'result': failed ? 'failed' : 'ok',
        'status': status is int ? status : null,
      });
    }
  }

  // ---- sending

  /// The server switch (start, resume, every 30 min).
  void applySwitch(TraceSwitch value) {
    traceSwitch = value;
    _everyTimer?.cancel();
    _everyTimer = null;
    if (value.onAt(_clock())) {
      _everyTimer = Timer.periodic(Duration(minutes: value.everyMinutes), (_) {
        if (traceSwitch.onAt(_clock())) {
          send('switch', detail: 'every');
        }
      });
    }
  }

  /// A crash or error report also sends the trace.
  void onErrorReported() => send('error');

  /// Sends the buffer when the limits allow (1 per 60 s, 20 per hour; an
  /// error or suspicious trace may skip the 60 s wait once). True = handed
  /// to the sender.
  bool send(String reason, {String? detail}) {
    final out = sender;
    if (out == null || !traceSwitch.enabled) return false;
    final now = _clock();
    _sentHour.removeWhere((t) => now.difference(t) >= const Duration(hours: 1));
    if (_sentHour.length >= 20) return false;
    final last = _lastSent;
    if (last != null && now.difference(last) < const Duration(seconds: 60)) {
      if (reason == 'switch' || _skipUsed) return false;
      _skipUsed = true;
    } else {
      _skipUsed = false;
    }
    _lastSent = now;
    _sentHour.add(now);
    try {
      out(body(reason, detail: detail));
    } catch (_) {
      return false;
    }
    return true;
  }

  /// The trace body (TelemetryTrace), cut to [maxBodyBytes] (oldest first).
  Map<String, Object?> body(String reason, {String? detail}) {
    var list = [for (final e in _items) e.toJson()];
    Map<String, Object?> make() => {
      'kind': 'trace',
      'app': app,
      'platform': ?platform,
      'appVersion': ?appVersion,
      'reason': reason,
      if (detail != null && !TraceScrub.unsafe(detail)) 'detail': detail,
      'events': list,
    };
    var b = make();
    while (list.isNotEmpty &&
        utf8.encode(jsonEncode(b)).length > maxBodyBytes) {
      list = list.sublist(list.length > 20 ? 20 : 1);
      b = make();
    }
    return b;
  }

  void dispose() {
    _saveTimer?.cancel();
    _everyTimer?.cancel();
  }
}

/// Reads GET /telemetry/trace-switch at start, on resume and every 30 min.
class TraceSwitchReader with WidgetsBindingObserver {
  TraceSwitchReader(this.read, this.trace);

  final Future<Map<String, Object?>?> Function() read;
  final TraceLog trace;
  Timer? _timer;

  void start() {
    unawaited(refresh());
    // Every 30 minutes while in front; away, nothing is read (the return to
    // the front reads it, below).
    _timer = Timer.periodic(const Duration(minutes: 30), (_) {
      if (appInFront()) unawaited(refresh());
    });
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // No binding (a plain test).
    }
  }

  Future<void> refresh() async {
    final raw = await read();
    if (raw != null) trace.applySwitch(TraceSwitch.fromJson(raw));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  void stop() {
    _timer?.cancel();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {
      // No binding (a plain test): nothing to remove.
    }
  }
}
