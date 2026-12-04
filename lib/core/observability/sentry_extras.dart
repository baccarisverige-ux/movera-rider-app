import 'dart:async';

/// Contract v0.18.201 (`contract.json#sentryTest`; owner 2026-12-04, Rules
/// plan/sentry-check-2026-12-04.md): the admin's one-shot Sentry test event
/// and the opt-in handled network errors, both behind the same Sentry switch.
/// Only fixed texts are sent (they are in `contract.json#sentry.allow
/// .messages`); never a URL with ids or a query, headers, bodies or the error
/// text.
const sentryTestMessage = 'Movera Sentry test';

/// `contract.json#sentryTest.netErrors.kinds`: kind -> the fixed message.
const sentryNetErrorMessages = <String, String>{
  'timeout': 'Network error: timeout',
  'connection': 'Network error: connection',
  'tls': 'Network error: tls',
  'server': 'Network error: server',
  'other': 'Network error: other',
};

final _testId = RegExp(r'^[0-9a-f]{16}$');

/// GET /telemetry/sentry-switch: { on, netErrors?, testId? }.
class SentrySwitchAnswer {
  const SentrySwitchAnswer({
    required this.on,
    this.netErrors = false,
    this.testId,
  });

  final bool on;

  /// True only while on AND the admin setting "Send network errors" is on.
  final bool netErrors;

  /// The newest unexpired test request (16 lowercase hex), or null.
  final String? testId;

  /// null = not an answer (the caller keeps things as they are).
  static SentrySwitchAnswer? fromJson(Object? map) {
    if (map is! Map) return null;
    final on = map['on'] == true;
    final id = map['testId'];
    return SentrySwitchAnswer(
      on: on,
      netErrors: on && map['netErrors'] == true,
      testId: on && id is String && _testId.hasMatch(id) ? id : null,
    );
  }
}

/// Sends exactly ONE test event per new testId; the sent ids are kept in
/// memory, so the every-minute check never sends the same test twice.
class SentryTestSender {
  SentryTestSender(this.send);

  final Future<void> Function(String message) send;
  final Set<String> _sent = <String>{};

  /// true = a test event was sent now.
  Future<bool> maybeSend(String? testId) async {
    if (testId == null || !_testId.hasMatch(testId) || _sent.contains(testId)) {
      return false;
    }
    _sent.add(testId);
    try {
      await send(sentryTestMessage);
    } catch (_) {
      // Never fatal; the admin card simply shows no arrival.
    }
    return true;
  }
}

/// `contract.json#sentryTest.netErrors.kindRule`: the kind of a failed call,
/// or null when it is not sent (any answer below 500, a cancelled call).
/// [status] is the HTTP status (int) or the bug log's result text
/// ('timeout', 'offline', ...); [error] the caught error, read by its type
/// name only (never its text, which can hold a URL).
String? sentryNetErrorKind(Object? status, [Object? error]) {
  if (status is int) return status >= 500 && status <= 599 ? 'server' : null;
  final type = error == null ? '' : error.runtimeType.toString().toLowerCase();
  final result = status is String ? status.toLowerCase() : '';
  if (result.contains('cancel') || type.contains('cancel')) return null;
  if (result == 'timeout' || type.contains('timeout')) return 'timeout';
  if (type.contains('handshake') ||
      type.contains('tls') ||
      type.contains('certificate')) {
    return 'tls';
  }
  if (type.contains('socket') ||
      type.contains('clientexception') ||
      type.contains('connection') ||
      (error == null && result == 'offline')) {
    return 'connection';
  }
  return 'other';
}

/// Adds the http breadcrumb and sends the fixed message [msg] (level warning).
typedef SentryNetErrorSend =
    Future<void> Function(String msg, String method, String route, int? code);

/// The network-error sender with the client-side limits of
/// `contract.json#sentryTest.netErrors.rateLimit`: at most 1 event per kind
/// per 5 minutes and 10 per hour; everything over the limit is dropped.
class SentryNetErrorReporter {
  SentryNetErrorReporter({required this.send, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Adds one http breadcrumb (method, status, route template) and sends the
  /// fixed message at level warning.
  final SentryNetErrorSend send;
  final DateTime Function() _clock;

  /// On only while Sentry is started AND the switch answered netErrors true.
  bool enabled = false;

  static const perKind = Duration(minutes: 5);
  static const perHour = 10;

  final Map<String, DateTime> _lastByKind = <String, DateTime>{};
  final List<DateTime> _sent = <DateTime>[];

  /// [route] must already be a route template (no host, query or ids).
  /// true = an event was sent.
  bool report(String method, String route, Object? status, [Object? error]) {
    if (!enabled) return false;
    final kind = sentryNetErrorKind(status, error);
    if (kind == null) return false;
    final now = _clock();
    final last = _lastByKind[kind];
    if (last != null && now.difference(last) < perKind) return false;
    _sent.removeWhere((t) => now.difference(t) >= const Duration(hours: 1));
    if (_sent.length >= perHour) return false;
    _lastByKind[kind] = now;
    _sent.add(now);
    final path = route.split('?').first.split('#').first;
    unawaited(
      send(
        sentryNetErrorMessages[kind]!,
        method.toUpperCase(),
        path,
        status is int ? status : null,
      ).catchError((Object _) {}),
    );
    return true;
  }
}
