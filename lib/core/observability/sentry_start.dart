import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:movera_rider/core/observability/sentry_allow.dart';

/// Contract v0.18.196 (`contract.json#sentry`; owner 2026-12-02 "Yes, add
/// Sentry" (EU), next to the crash catcher and the bug log, which keep
/// working unchanged): the DSN comes only from the build define
/// `--dart-define=SENTRY_DSN` (CI: the GitHub secret SENTRY_DSN). Sentry
/// starts only when the DSN is set AND the server answered on for this app
/// (GET /telemetry/sentry-switch?app=); nothing starts from a kept answer.
/// The switch is read again when the app comes back to the front: off closes
/// Sentry at once.
const sentryDsn = String.fromEnvironment('SENTRY_DSN');

/// production only when the build passes --dart-define=SENTRY_ENVIRONMENT=
/// production (the production release workflows); every other build: test.
const sentryEnvironment =
    String.fromEnvironment('SENTRY_ENVIRONMENT') == 'production'
    ? 'production'
    : 'test';

/// The privacy part, on plain SentryOptions too (the real-SDK test uses it):
/// allowlist beforeSend / beforeBreadcrumb (contract.json#sentry.allow),
/// no default PII, tracing off (no transactions or spans; the hooks drop any
/// that still come). [userId] gives the signed-in id at send time.
void applySentryAllowlist(
  SentryOptions options, {
  required String role,
  Future<String?> Function()? userId,
}) {
  options
    ..sendDefaultPii = false
    ..tracesSampleRate = 0
    ..beforeSend = ((event, hint) async {
      final id = userId == null ? event.user?.id : await userId();
      return sentryAllowEvent(event, role: role, userId: id);
    })
    ..beforeSendTransaction = ((tx, hint) => null)
    ..beforeBreadcrumb = ((crumb, hint) => sentryAllowBreadcrumb(crumb));
}

/// `contract.json#sentry.options` + `.allow`: native crashes, ANR / app hangs
/// (5 s), no screenshot or view tree, no native HTTP breadcrumbs or
/// failed-request events, release = version + build, and the allowlist.
void configureSentryOptions(
  SentryFlutterOptions options, {
  required String dsn,
  required String release,
  required String role,
  String environment = sentryEnvironment,
  Future<String?> Function()? userId,
  bool isWeb = kIsWeb,
}) {
  options
    ..dsn = dsn
    ..release = release
    ..environment = environment
    ..enableAutoPerformanceTracing = false
    ..enableNativeCrashHandling = true
    ..anrEnabled = true
    ..anrTimeoutInterval = const Duration(seconds: 5)
    ..enableAppHangTracking = true
    ..appHangTimeoutInterval = const Duration(seconds: 5)
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    // iOS / Android: the native SDK's HTTP breadcrumbs and failed-request
    // events carry raw URL queries; both are off (contract.json#sentry.scrub).
    ..recordHttpBreadcrumbs = false
    ..captureFailedRequests = false
    // Web: no Sentry JS SDK (no CDN script, no JS global handlers); Dart
    // errors still go out through the Dart scrubber.
    ..autoInitializeNativeSdk = !isWeb;
  applySentryAllowlist(options, role: role, userId: userId);
}

/// The user { id } and the role on the Sentry scope, so native crash and
/// hang events (sent by the native SDK, not through beforeSend) carry them;
/// null id = signed out (the user is cleared).
Future<void> applySentryIdentity(String? id, String role) async {
  // Never throws: Sentry is already started when this runs.
  try {
    await Sentry.configureScope((scope) async {
      await scope.setUser(id == null ? null : SentryUser(id: id));
      await scope.setTag('role', role);
    });
  } catch (_) {
    // A scope problem must not stop the app or undo the start.
  }
}

/// The internal id (`sub`) of a signed-in access token; null otherwise. Only
/// this id ever goes to Sentry, never a name, phone or e-mail.
String? tokenSubject(String? jwt) {
  if (jwt == null) return null;
  final parts = jwt.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    final sub = payload is Map ? payload['sub'] : null;
    return sub is String && RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(sub)
        ? sub
        : null;
  } catch (_) {
    return null;
  }
}

/// Decides and starts. `init` / `close` are Sentry's in the app and fakes
/// in the tests. Never throws: a Sentry problem must not stop the app.
class SentryStarter {
  SentryStarter({
    required this.dsn,
    required this.readSwitch,
    required this.init,
    required this.close,
  });

  final String dsn;
  final Future<bool?> Function() readSwitch;
  final Future<void> Function() init;
  final Future<void> Function() close;
  bool started = false;

  /// At start, on every return to the front and every minute: on (and not
  /// started) = init; off = close at once; no answer = nothing changes.
  Future<void> check() async {
    if (dsn.trim().isEmpty) return;
    try {
      final on = await readSwitch();
      if (on == true && !started) {
        // Started only after init succeeded; a failed init is tried again at
        // the next check.
        await init();
        started = true;
      } else if (on == false && started) {
        started = false;
        await close();
      }
    } catch (_) {
      // Never shown and never fatal.
    }
  }
}
