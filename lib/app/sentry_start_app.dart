import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/core/observability/sentry_identity_keeper.dart';
import 'package:movera_rider/core/observability/sentry_extras.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:movera_rider/core/observability/trace_log.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:movera_rider/core/observability/app_in_front.dart';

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
  final userId = SentryIdentityKeeper(
    readId: () async => tokenSubject(await sink.accessToken?.call()),
    unreadable: () => tokensUnreadable(AppScope.instance.tokens),
  );
  // v0.18.201 (contract.json#sentryTest): one test event per new testId and,
  // only while the switch says netErrors, rate-limited handled network errors
  // (fixed text + one route-template breadcrumb; no ids, query or bodies).
  final tests = SentryTestSender(
    (message) => Sentry.captureMessage(message, level: SentryLevel.info),
  );
  final netErrors = SentryNetErrorReporter(
    send: (msg, method, route, code) async {
      await Sentry.addBreadcrumb(
        Breadcrumb.http(
          url: Uri.parse(route),
          method: method,
          statusCode: code,
        ),
      );
      await Sentry.captureMessage(msg, level: SentryLevel.warning);
    },
  );
  TraceLog.instance.netErrorHook = netErrors.report;
  late final SentryStarter starter;
  starter = SentryStarter(
    dsn: sentryDsn,
    readSwitch: sink.readSentrySwitch,
    readAnswer: sink.readSentrySwitchAnswer,
    onAnswer: (answer) async {
      netErrors.enabled = starter.started && answer.netErrors;
      if (starter.started) await tests.maybeSend(answer.testId);
    },
    init: () async {
      await SentryFlutter.init(
        (o) => configureSentryOptions(
          o,
          dsn: sentryDsn,
          release: 'movera-rider@$appVersion',
          role: 'rider',
          userId: userId.call,
        ),
      );
      await applySentryIdentity(await userId(), 'rider');
    },
    close: Sentry.close,
  );
  await starter.check();
  // Every minute while in front: the switch again (off closes at once) and
  // the signed-in id. Away, nothing is asked (3B job 6): the return to the
  // front asks at once, below.
  Timer.periodic(const Duration(minutes: 1), (_) async {
    if (!appInFront()) return;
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
