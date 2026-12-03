import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// v0.18.196 (`contract.json#sentry`; owner 2026-12-02): starts Sentry (EU)
/// next to the crash catcher, only with the SENTRY_DSN define and the
/// server answering on. Sentry gets the internal id and the tag role=rider
/// only, on the scope too (native crashes); the id is read again at send
/// time, on every return to the front and every minute (sign-in, sign-out,
/// account switch). On return to the front and every minute the switch is
/// read again: off closes Sentry at once.
Future<void> startRiderSentry() async {
  final sink = AppScope.instance.observabilitySink;
  if (sink == null) return;
  if (sentryDsn.isEmpty) return;
  Future<String?> userId() async =>
      tokenSubject(await sink.accessToken?.call());
  final starter = SentryStarter(
    dsn: sentryDsn,
    readSwitch: sink.readSentrySwitch,
    init: () async {
      await SentryFlutter.init(
        (o) => configureSentryOptions(
          o,
          dsn: sentryDsn,
          release: 'movera-rider@$appVersion',
          role: 'rider',
          userId: userId,
        ),
      );
      await applySentryIdentity(await userId(), 'rider');
    },
    close: Sentry.close,
  );
  await starter.check();
  // Every minute: the switch again (off closes at once) and the signed-in id.
  Timer.periodic(const Duration(minutes: 1), (_) async {
    await starter.check();
    if (starter.started) await applySentryIdentity(await userId(), 'rider');
  });
  WidgetsBinding.instance.addObserver(
    _SentryResume(() async {
      await starter.check();
      if (starter.started) await applySentryIdentity(await userId(), 'rider');
    }),
  );
}

class _SentryResume with WidgetsBindingObserver {
  _SentryResume(this.onResume);
  final Future<void> Function() onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(onResume().catchError((Object _) {}));
    }
  }
}
