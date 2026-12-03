import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/sentry_start_app.dart' deferred as sentry_app;
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/core/observability/crash_catcher.dart';
import 'package:movera_rider/core/observability/crash_files.dart';
import 'package:movera_rider/core/observability/crash_report.dart';
import 'package:movera_rider/core/observability/observability.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

/// Owner 2026-11-24 "Add to admin all kind of crash" (contract v0.18.158
/// `contract.json#crashCatcher`): starts the crash catcher of a live build
/// (where crash reports go out): the unclean end of the last run is
/// reported, the running marker and the freeze watch start, the main
/// isolate's own errors are listened to, reports a previous run could not
/// send go again, and the zone's `crashReports.on` is followed.
Future<void> startCrashCatcher() async {
  final sink = AppScope.instance.observabilitySink;
  if (sink == null) return;
  final files = await openCrashFiles();
  final version = CrashReport.splitVersion(appVersion);
  final catcher = CrashCatcher(
    files: files ?? MemoryCrashFiles(),
    markerSupported: files != null && crashMarkerSupported,
    appVersion: version.version,
    build: version.build,
    send: (event) => Observability.crashes.record(
      event.message,
      StackTrace.fromString(event.stack),
      extra: {
        'kind': event.kind,
        'screen': ?event.screen,
        'nativeReason': ?event.nativeReason,
        'freezeMs': ?event.freezeMs,
        'breadcrumbs': ?event.breadcrumbs,
        ...event.extra,
      },
    ),
  );
  // v0.18.193 (contract.json#diagnosticTrace): the bug log keeps its file
  // next to the crash files and sends through the same outbox.
  final trace = TraceLog.instance
    ..app = 'rider'
    ..platform = sink.platform
    ..appVersion = sink.appVersion
    ..sender = sink.sendTrace;
  if (files != null) trace.attachFile(files.read, files.write);
  sink.onReported = trace.onErrorReported;
  trace.lifecycle('start');
  TraceSwitchReader(sink.readTraceSwitch, trace).start();
  CrashCatcher.instance = catcher;
  CrashReport.context = catcher.context;
  if (files != null) sink.outbox = catcher.outbox;
  sink.resendOutbox();
  catcher.start();
  listenToIsolateErrors(
    (error, stack) => Observability.crashes.record(
      error,
      stack,
      extra: const {'kind': CrashReport.kindDartError, 'operation': 'isolate'},
    ),
  );
  final config = AppScope.instance.riderConfig;
  if (config is ApiRiderConfigRepository) {
    Future<void> follow() async {
      try {
        final current = await config.current();
        catcher.reportingOn = current.crashReportsOn;
        CrashReport.currentZoneId = config.homeZoneId;
      } catch (_) {
        // Never shown and never fatal: a crash report must not crash the app.
      }
    }

    config.addListener(() => unawaited(follow()));
    unawaited(follow());
  }
  CrashBreadcrumbs.instance.add('lifecycle', 'start');
  // v0.18.196 (contract.json#sentry): Sentry next to the crash catcher;
  // never awaited, never fatal.
  unawaited(_startSentry().catchError((Object _) {}));
}

/// v0.18.196 Sentry, loaded on demand (coordinator 2026-12-03 "Go with (b)"):
/// the Sentry SDK is a deferred library, so the web build's main.dart.js
/// stays inside its budget; it is only fetched when the build has a
/// SENTRY_DSN. On iOS / Android loadLibrary completes at once (one AOT
/// program): the start is the same as before.
const _sentryDsnDefined = String.fromEnvironment('SENTRY_DSN') != '';

Future<void> _startSentry() async {
  if (!_sentryDsnDefined) return;
  await sentry_app.loadLibrary();
  await sentry_app.startRiderSentry();
}
