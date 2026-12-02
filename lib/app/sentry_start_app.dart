import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// v0.18.196 (`contract.json#sentry`; owner 2026-12-02): starts Sentry (EU)
/// next to the crash catcher, only with the SENTRY_DSN define and the
/// server switch on. Sentry gets the rider's internal id and the tag
/// role=rider only.
Future<void> startRiderSentry() async {
  final sink = AppScope.instance.observabilitySink;
  if (sink == null || sentryDsn.isEmpty) return;
  final prefs = await SharedPreferences.getInstance();
  const key = 'movera.sentry.on';
  final starter = SentryStarter(
    dsn: sentryDsn,
    readSwitch: sink.readSentrySwitch,
    readCached: () async => prefs.getBool(key),
    writeCached: (on) => prefs.setBool(key, on),
    init: () => SentryFlutter.init(
      (o) => configureSentryOptions(
        o,
        dsn: sentryDsn,
        release: 'movera-rider@$appVersion',
        role: 'rider',
      ),
    ),
    close: Sentry.close,
  );
  await starter.start();
  if (!starter.started) return;
  final id = tokenSubject(await sink.accessToken?.call());
  if (id != null) await Sentry.configureScope((s) => s.setUser(SentryUser(id: id)));
}
