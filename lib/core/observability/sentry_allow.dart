import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:movera_rider/core/observability/sentry_scrub.dart';

/// Contract v0.18.196 (`contract.json#sentry.allow`; Fable round 4 design
/// change 2026-12-02): the event Sentry receives is rebuilt from an
/// ALLOWLIST, deny by default. Same rules as the admin panel and the server
/// relay (sentryAllow.ts). The regex scrubber is only a second layer.
/// - exception: type + stack frames (file, function, line, column, in_app)
///   + mechanism type / handled; the message only when it is one of
///   [sentryAllowedMessages], else "[message removed]";
/// - message: the same rule;
/// - breadcrumbs: category, type, level, timestamp; data only navigation
///   from / to and http method / status_code / url as path templates;
/// - contexts: os / browser / runtime name + version, device model + family
///   + simulator + arch, app version + build + in_foreground (by kind);
/// - tags: role only; user: { id } only; no extra, request, threads,
///   fingerprint, culprit, server name or transaction.
const sentryAllowedMessages = <String>[
  '[message removed]',
  'Null check operator used on a null value',
  'Unexpected null value.',
  'Bad state: No element',
  'Bad state: Too many elements',
  'Bad state: Stream has already been listened to.',
  'setState() called after dispose()',
  'Connection closed before full header was received',
  'Connection refused',
  'Connection reset by peer',
  'Connection timed out',
  'Software caused connection abort',
  'Failed host lookup',
  'Failed to fetch',
  'Load failed',
  'NetworkError when attempting to fetch resource.',
  'Network request failed',
  'ResizeObserver loop completed with undelivered notifications.',
  'ResizeObserver loop limit exceeded',
  'Request timed out',
  // v0.18.201 (contract.json#sentryTest): the test event and the five
  // handled network-error kinds.
  'Movera Sentry test',
  'Network error: timeout',
  'Network error: connection',
  'Network error: tls',
  'Network error: server',
  'Network error: other',
];
const sentryRemoved = '[message removed]';

final _type = RegExp(r'^[A-Za-z_$][\w$.<>]{0,80}$');
final _frame = RegExp(r'^[A-Za-z_$<./\\][\w$<>./\\:-]{0,199}$');
final _category = RegExp(r'^[a-z][a-z0-9_.-]{0,40}$');
final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
final _version = RegExp(
  r'^\d{1,6}(?:\.\d{1,6}){1,3}(?:[+-][\w.]{1,20})?$|^\d{1,6}$',
);
final _model = RegExp(r'^(?=.*\d)(?=.*[A-Za-z])[A-Za-z0-9,_.-]{1,40}$');
final _release = RegExp(
  r'^(?:movera-(?:rider|driver|admin)@)?(?:\d{1,6}(?:\.\d{1,6}){1,3}(?:[+-][\w.]{1,20})?|dev|(?=[0-9a-f]*[a-f])[0-9a-f]{7,40})$',
);
const _names = {
  'iOS',
  'iPadOS',
  'Android',
  'macOS',
  'Mac OS X',
  'Windows',
  'Linux',
  'Chrome OS',
  'Chrome',
  'Chrome Mobile',
  'Chrome Mobile iOS',
  'Firefox',
  'Safari',
  'Mobile Safari',
  'Edge',
  'Opera',
  'Samsung Internet',
  'Dart',
  'Flutter',
  'node',
};
const _families = {
  'iPhone',
  'iPad',
  'Android',
  'Mac',
  'Desktop',
  'Pixel',
  'Samsung',
  'Huawei',
  'Xiaomi',
  'OnePlus',
};
const _archs = {
  'arm64',
  'arm64e',
  'arm64-v8a',
  'armeabi-v7a',
  'armv7',
  'x86',
  'x86_64',
};
const _methods = {'GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'};
const _roles = {'rider', 'driver', 'admin'};

String sentrySafeMessage(String? m) =>
    m != null && sentryAllowedMessages.contains(m.trim())
    ? m.trim()
    : sentryRemoved;

String sentrySafeType(String? t) =>
    t != null && _type.hasMatch(t) ? t : 'Error';

String? _ok(String? v, bool Function(String) test) =>
    v != null && test(v) && scrubSentryText(v) == v ? v : null;
String? _name(String? v) => _ok(v, _names.contains);
String? _ver(String? v) => _ok(v, _version.hasMatch);

String? sentryFrameText(String? v) {
  if (v == null) return null;
  final cut = v
      .split('?')
      .first
      .split('#')
      .first
      .replaceAll('<anonymous closure>', '<closure>')
      .replaceFirst(RegExp(r'^(?:async|new) '), '');
  return _frame.hasMatch(cut) ? cut : '[frame]';
}

/// The only path segments kept in a template; every other segment is :x.
const sentryRouteWords = <String>{
  'account',
  'admin',
  'alerts',
  'api',
  'arrived',
  'auth',
  'autocomplete',
  'bonus',
  'calls',
  'cancel',
  'car',
  'cars',
  'chat',
  'config',
  'content',
  'crashes',
  'dashboard',
  'devices',
  'dispatch',
  'documents',
  'driver',
  'drivers',
  'earnings',
  'end',
  'errors',
  'events',
  'finance',
  'finish',
  'fleet',
  'games',
  'geocode',
  'growth',
  'health',
  'healthz',
  'help',
  'history',
  'home',
  'invite',
  'legal',
  'live',
  'locations',
  'login',
  'map',
  'me',
  'menu',
  'messages',
  'notifications',
  'offer',
  'offers',
  'offline',
  'onboarding',
  'online',
  'otp',
  'path',
  'payments',
  'payouts',
  'pickup',
  'places',
  'pricing',
  'privacy',
  'profile',
  'promotion',
  'promotions',
  'push',
  'quote',
  'quotes',
  'radar',
  'rating',
  'refresh',
  'reports',
  'reservations',
  'reverse-geocode',
  'rider',
  'riders',
  'route',
  'routes',
  'safety',
  'search',
  'sentry',
  'settings',
  'share',
  'sign-in',
  'sign-out',
  'signup',
  'sos',
  'start',
  'status',
  'stream',
  'support',
  'team',
  'telemetry',
  'terms',
  'ticket',
  'tickets',
  'traces',
  'trip',
  'trips',
  'upgrade',
  'upgrade-quote',
  'v1',
  'vehicles',
  'wallet',
  'zone',
  'zones',
};

/// A path as a template: no scheme, host, query or fragment; a segment not
/// in [sentryRouteWords] = :x.
String? sentryPathTemplate(Object? raw) {
  if (raw is! String) return null;
  final path = raw
      .replaceFirst(RegExp(r'^[a-z]+://[^/]+', caseSensitive: false), '')
      .split('?')
      .first
      .split('#')
      .first;
  return path
      .split('/')
      .take(12)
      .map((s) => s.isEmpty || sentryRouteWords.contains(s) ? s : ':x')
      .join('/');
}

Breadcrumb? sentryAllowBreadcrumb(Breadcrumb? c) {
  if (c == null) return null;
  final category = c.category != null && _category.hasMatch(c.category!)
      ? c.category
      : null;
  final type = c.type != null && _category.hasMatch(c.type!) ? c.type : null;
  final data = c.data;
  final kind = category ?? type ?? '';
  Map<String, dynamic>? d;
  if (data != null && kind == 'navigation') {
    d = {
      for (final k in const ['from', 'to'])
        if (sentryPathTemplate(data[k]) != null) k: sentryPathTemplate(data[k]),
    };
  } else if (data != null &&
      (kind == 'http' || kind == 'fetch' || kind == 'xhr')) {
    final method = data['method'] is String
        ? (data['method'] as String).toUpperCase()
        : '';
    d = {
      if (_methods.contains(method)) 'method': method,
      if (data['status_code'] is int) 'status_code': data['status_code'],
      if (sentryPathTemplate(data['url']) != null)
        'url': sentryPathTemplate(data['url']),
    };
  }
  return Breadcrumb(
    category: category,
    type: type,
    level: c.level,
    timestamp: c.timestamp,
    data: d == null || d.isEmpty ? null : d,
  );
}

SentryStackTrace? _frames(SentryStackTrace? st) {
  if (st == null) return null;
  final frames = st.frames.length > 60
      ? st.frames.sublist(st.frames.length - 60)
      : st.frames;
  return SentryStackTrace(
    frames: [
      for (final f in frames)
        SentryStackFrame(
          fileName: sentryFrameText(f.fileName),
          absPath: sentryFrameText(f.absPath),
          function: sentryFrameText(f.function),
          module: sentryFrameText(f.module),
          package: sentryFrameText(f.package),
          lineNo: f.lineNo,
          colNo: f.colNo,
          inApp: f.inApp,
        ),
    ],
  );
}

/// beforeSend: a new event from the allowed fields only. [userId] = the
/// signed-in internal id (null = signed out).
SentryEvent sentryAllowEvent(
  SentryEvent e, {
  required String role,
  required String? userId,
}) {
  final c = e.contexts;
  final os = c.operatingSystem;
  final device = c.device;
  final app = c.app;
  final browser = c.browser;
  final runtimes = [
    for (final r in c.runtimes)
      if (_name(r.name) != null)
        SentryRuntime(name: r.name, version: _ver(r.version)),
  ];
  final out = SentryEvent(
    eventId: e.eventId,
    timestamp: e.timestamp,
    platform: e.platform,
    level: e.level,
    environment: e.environment,
    sdk: e.sdk,
    debugMeta: e.debugMeta,
    release: _ok(e.release, _release.hasMatch),
    dist: _ok(e.dist, _release.hasMatch),
    message: e.message == null
        ? null
        : SentryMessage(sentrySafeMessage(e.message!.formatted)),
    exceptions: e.exceptions == null
        ? null
        : [
            for (final x in e.exceptions!.take(10))
              SentryException(
                type: sentrySafeType(x.type),
                value: sentrySafeMessage(x.value),
                stackTrace: _frames(x.stackTrace),
                mechanism: x.mechanism == null
                    ? null
                    : Mechanism(
                        type: sentrySafeType(x.mechanism!.type),
                        handled: x.mechanism!.handled,
                      ),
              ),
          ],
    breadcrumbs: e.breadcrumbs == null
        ? null
        : [
            for (final b
                in e.breadcrumbs!.length > 50
                    ? e.breadcrumbs!.sublist(e.breadcrumbs!.length - 50)
                    : e.breadcrumbs!)
              sentryAllowBreadcrumb(b)!,
          ],
    contexts: Contexts(
      operatingSystem: os == null
          ? null
          : SentryOperatingSystem(
              name: _name(os.name),
              version: _ver(os.version),
              build: _ok(os.build, _model.hasMatch),
            ),
      device: device == null
          ? null
          : SentryDevice(
              model: _ok(device.model, _model.hasMatch),
              family: _ok(device.family, _families.contains),
              arch: _ok(device.arch, _archs.contains),
              simulator: device.simulator,
            ),
      app: app == null
          ? null
          : SentryApp(
              version: _ver(app.version),
              build: _ver(app.build),
              inForeground: app.inForeground,
            ),
      browser: browser == null
          ? null
          : SentryBrowser(
              name: _name(browser.name),
              version: _ver(browser.version),
            ),
      runtimes: runtimes,
    ),
    tags: _roles.contains(role) ? {'role': role} : null,
    user: userId != null && _id.hasMatch(userId)
        ? SentryUser(id: userId)
        : null,
  );
  return out;
}
