import 'dart:async';
import 'dart:convert';

import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:movera_rider/core/observability/sentry_scrub.dart';

/// Contract v0.18.196 (`contract.json#sentry`; owner 2026-12-02 "Yes, add
/// Sentry" (EU), next to the crash catcher and the bug log, which keep
/// working unchanged): the DSN comes only from the build define
/// `--dart-define=SENTRY_DSN` (CI: the GitHub secret SENTRY_DSN). Sentry
/// starts only when the DSN is set AND the server switch for this app is on
/// (GET /telemetry/sentry-switch?app=). The last answer is kept and used at
/// the next start; with no answer yet Sentry waits (default off).
const sentryDsn = String.fromEnvironment('SENTRY_DSN');

/// `contract.json#sentry.options`: no default PII, traces 0.1, native
/// crashes, ANR / app hangs (5 s), no screenshot or view tree, the
/// scrubber as beforeSend and beforeBreadcrumb, release = version + build.
void configureSentryOptions(
  SentryFlutterOptions options, {
  required String dsn,
  required String release,
  required String role,
}) {
  options
    ..dsn = dsn
    ..release = release
    ..sendDefaultPii = false
    ..tracesSampleRate = 0.1
    ..enableNativeCrashHandling = true
    ..anrEnabled = true
    ..anrTimeoutInterval = const Duration(seconds: 5)
    ..enableAppHangTracking = true
    ..appHangTimeoutInterval = const Duration(seconds: 5)
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..beforeSend = ((event, hint) {
      event.tags = {...?event.tags, 'role': role};
      return scrubSentryEvent(event);
    })
    ..beforeBreadcrumb = ((crumb, hint) => scrubSentryBreadcrumb(crumb));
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
    required this.readCached,
    required this.writeCached,
    required this.init,
    required this.close,
  });

  final String dsn;
  final Future<bool?> Function() readSwitch;
  final Future<bool?> Function() readCached;
  final Future<void> Function(bool on) writeCached;
  final Future<void> Function() init;
  final Future<void> Function() close;
  bool started = false;

  Future<void> start() async {
    if (dsn.trim().isEmpty) return;
    try {
      if (await readCached() == true) await _on();
      final on = await readSwitch();
      if (on == null) return;
      await writeCached(on);
      if (on) {
        await _on();
      } else if (started) {
        started = false;
        await close();
      }
    } catch (_) {
      // Never shown and never fatal.
    }
  }

  Future<void> _on() async {
    if (started) return;
    started = true;
    await init();
  }
}
