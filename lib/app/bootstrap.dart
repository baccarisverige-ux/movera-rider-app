import 'dart:async';

import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/app/app_start.dart';
import 'package:movera_rider/core/config/emergency_numbers.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/preview/preview_mode.dart';
import 'package:movera_rider/features/messages/data/chat_read_marks.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/bundled_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/signed_in_loads.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/debug/movera_qa.dart';
import 'package:movera_rider/features/home/application/home_controller.dart';
import 'package:movera_rider/core/debug/web_qa_hooks.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/maps/native_maps_config.dart';
import 'package:movera_rider/app/crash_catcher_start.dart';
import 'package:movera_rider/core/observability/crash_report.dart';
import 'package:movera_rider/core/observability/restart_watch.dart';
import 'package:movera_rider/core/web/web_ride_pagehide.dart';
import 'package:movera_rider/core/web/web_splash.dart';
import 'package:movera_rider/features/auth/application/fresh_install_reset.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/notifications/application/card_debt_notice.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/push_coordinator.dart';
import 'package:movera_rider/features/notifications/presentation/notifications.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/web/start_draw_signal.dart';
import 'package:movera_rider/features/ride_booking/application/rider_trip_watch.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/ride_booking/data/web_ride_seed.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/safety/data/prefs_sos_not_sent_flag.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/presentation/sos_not_sent_notice.dart';

PushCoordinator? _pushCoordinator;

Future<void> _registerExistingPushSession() async {
  if (AppScope.instance.environment.allowsMockTransport) return;
  final access = await AppScope.instance.tokens.readAccess();
  final refresh = await AppScope.instance.tokens.readRefresh();
  if (access?.isNotEmpty != true || refresh?.isNotEmpty != true) return;
  try {
    // Only a rider who accepted the in-app explanation; no cold OS prompt.
    await AppScope.instance.pushPermission.registerIfConsented(
      logEvent: 'push.session_restore_deferred',
    );
  } catch (error) {
    AppLog.warning(
      'push.session_restore_deferred',
      extra: {'error': error.toString()},
    );
  }
}

/// Push work that must not hold the first frame. rider-5: re-registering a
/// restored session's push (Firebase init, getToken, POST /push/devices)
/// was awaited before runApp, so a slow network kept the boot screen up for
/// as long as the API timeout. It now runs after the coordinator once a
/// real frame is painted, and nothing waits for it.
@visibleForTesting
void startPushAfterFirstFrame({
  required Future<void> Function() startCoordinator,
  required Future<void> Function() registerExisting,
}) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    // The HTML boot screen covers the blank page while the bundle loads.
    // Clear it once there is a real frame behind it, and before anything
    // slower runs, so the rider is not kept waiting on push registration.
    dismissWebSplash();
    unawaited(startCoordinator());
    unawaited(registerExisting());
  });
}

void _openNotificationsFromPush() {
  unawaited(() async {
    // Nothing opens over Sign in, and a second open does not stack a copy.
    if (await blockedOrHeld(() async {
      _openNotificationsFromPush();
      return true;
    })) {
      return;
    }
    pushPageOnce(() => const NotificationScreen(), AppRoutes.notifications);
  }());
}

/// uat-r1: a start-up step that reads or writes device storage must not
/// take the whole boot down. On iOS Safari a localStorage write can be
/// refused (Private Browsing on older iOS, a full origin, "Block All
/// Cookies"), and one such refusal in a step awaited before runApp left the
/// rider on the MOVERA boot screen for ever, which reads as "the app
/// crashed". The step is logged and skipped; what it would have loaded
/// keeps its defaults.
@visibleForTesting
/// Start-up: the trip watch follows the settings stream [config] and
/// starts. Its own function so a test drives the real wiring.
void wireTripWatch(ApiRiderConfigRepository config, RiderTripWatch watch) {
  // v0.18.32 P21: a trip made elsewhere reaches Home at once.
  config.eventTaps.add(watch.onConfigEvent);
  // E15: hints lost while the stream was down are read again.
  config.reconnectTaps.add(watch.onStreamReconnected);
  // v0.18.145 loadCut: the trip watch polls every 60 s while connected.
  config.streamUpTaps.add(watch.onStreamUp);
  watch.start();
}

/// Tests only: called with each boot step's name before the step, inside its
/// guard; a test can record the order or make a step throw.
@visibleForTesting
Future<void> Function(String step)? debugBootStepGate;

/// Tests only: the boot steps as the app runs them, without runApp.
@visibleForTesting
Future<void> runBootSteps() => _bootSteps();

/// Tests only: when set, a step whose name is not in it is not run (and not
/// counted as failed); [debugBootStepGate] is still called first.
@visibleForTesting
Set<String>? debugBootStepsToRun;

/// The whole start, handed on: what [start] throws is thrown again, uncaught
/// (the browser's page error; on a phone the zone gives it to
/// PlatformDispatcher.onError, the crash reports). On the web an uncaught
/// error does not reach PlatformDispatcher.onError, so it is [record]ed
/// here first, once.
@visibleForTesting
Future<void> startAndReport(
  Future<void> Function() start, {
  required void Function(Object error, StackTrace stack) record,
  bool web = kIsWeb,
}) async {
  try {
    await start();
  } catch (error, stack) {
    if (web) record(error, stack);
    rethrow;
  }
}

/// L-RIDER-SAFARI-START (owner 08:52, Q121 "keep it loud"): the first
/// failure of a [bootStep] marked loud (the steps that were not guarded
/// before), thrown again once all steps have run.
(Object, StackTrace)? _firstLoudFailure;

Future<void> bootStep(
  String name,
  Future<void> Function() step, {
  bool loud = false,
}) async {
  try {
    await debugBootStepGate?.call(name);
    if (debugBootStepsToRun case final run? when !run.contains(name)) return;
    await step();
  } catch (error, stackTrace) {
    // L-RIDER-SAFARI-START (owner 07:44): the step's NAME on the console,
    // also in a release build, and nothing of the error (no rider data).
    debugPrint('boot.step_failed $name');
    if (loud) _firstLoudFailure ??= (error, stackTrace);
    AppLog.error(
      'boot.step_failed',
      error: error,
      stackTrace: stackTrace,
      extra: {'step': name},
    );
  }
}

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  // L-a R1/R3 (owner Q5 A): a live build shows no sample zones or prices.
  LiveDataOnly.on = !AppEnv.current.allowsMockTransport;
  // Fast start (REMINDERS 144/145): position search and map loading start
  // with the intro, in parallel with every boot step (lib/app/app_start.dart).
  // L-RIDER-SAFARI-START: the address is read inside the start's net, and
  // a start error reaches the crash reports and the browser.
  await startAndReport(
    () => runAppStart(
      early: () {
        PreviewMode.readFromUrl();
        startBehindIntro();
      },
      boot: _bootSteps,
      firstScreen: _showFirstScreen,
    ),
    record: (error, stack) =>
        AppScope.instance.crashes.record(error, stack, fatal: true),
  );
}

Future<void> _bootSteps() async {
  _firstLoudFailure = null;
  // L-RIDER-SAFARI-START (owner 08:52): the crash handlers before any step,
  // so an error of the first steps (or of the early work) is recorded.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    // CODE-20: record() already logs it as a fatal `crash`; logging it a
    // second time counted every framework error twice.
    AppScope.instance.crashes.record(
      details.exception,
      details.stack ?? StackTrace.empty,
      // The library (e.g. "widgets library") is not a screen; the
      // sink takes the screen on top instead (contract v0.16.0).
      operation: details.library,
      fatal: true,
    );
    tellStartWatchdog(details.exception);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppScope.instance.crashes.record(error, stack, fatal: true);
    return true;
  };
  // UI-15: google_fonts families bundled, when present, mean no font download
  // at start. The app text (Inter) is a pubspec font and never downloads.
  //
  // L-RIDER-SAFARI-START: every step is its own guarded boot step, so one
  // that throws is logged and the later ones (the stored-session guard, SOS,
  // emergency numbers, crash catcher) still run before the first screen.
  await bootStep('fonts', configureBundledFonts, loud: true);
  // Before anything can call the API: a 401 during start-up still has a
  // Sign in screen to show.
  await bootStep(
    'session_expired_navigation',
    () async => registerSessionExpiredNavigation(),
    loud: true,
  );
  // Before the first map builds: an iOS build without a Maps key must show
  // the no-map fallback instead of crashing inside the Maps SDK.
  await bootStep('maps_config', NativeMapsConfig.load, loud: true);
  // APPLEBAR: know "iOS 26 system bar?" before Home first lays out its
  // sheet, so the sheet ends above Apple's bar from the first frame.
  await bootStep('glass_tab_bar', NativeGlassTabBar.warmUp, loud: true);
  await bootStep(
    'orientations',
    () => SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]),
    loud: true,
  );
  await bootStep(
    'ride_pagehide',
    () async =>
        installWebRidePagehide(RideRestoreCoordinator.instance.onPageHide),
    loud: true,
  );
  // Public web gets one navigation-only bridge for Safety. It exposes no
  // ride seeding, matching controls, or Safety mutations.
  await bootStep(
    'safety_bridge',
    () async => installSafetyNavigationBridge(
      () => pushPageOnce(() => const SafetyHub(), AppRoutes.safety),
    ),
    loud: true,
  );

  // Debug / MOVERA_QA keeps the broader mutation-capable QA hooks gated off
  // from public release builds.
  await bootStep('qa_hooks', () async {
    if (moveraQaHooksEnabled) {
      registerWebQaHooks();
      installRideCheckQaHook();
      installFrameTimingQaHook();
    }
  }, loud: true);
  await bootStep(
    'map_owner_debug',
    () async => AppScope.instance.maps.onOwnerDebug = reportMapOwner,
    loud: true,
  );
  // Ride check (RC1): the trip screen checks live positions against the
  // admin's triggers. On in the app; widget tests turn it on themselves.
  RideCheckController.tripMonitoring = true;

  // v0.18.158 (owner 2026-11-24 "Add to admin all kind of crash"): the
  // last run's unclean end, the running marker, the freeze watch, the main
  // isolate's errors, the unsent reports and the zone's crashReports.on.
  await bootStep('crash_catcher', startCrashCatcher);
  // L-RIDER-SAFARI-START: the page's sign that a frame was really drawn,
  // for the start watchdog in web/index.html (web only; prints nothing).
  await bootStep('start_draw_signal', () async {
    final reports = AppScope.instance.observabilitySink;
    installStartDrawSignal(
      report: reports == null
          ? null
          : (message) => reports.record(
              message,
              StackTrace.empty,
              extra: const {'kind': CrashReport.kindError},
            ),
    );
  });

  // Owner 2026-11-07 ("5. Mouchard redémarrage"): proof of a page that iOS
  // restarts from zero (live web builds only: the sink is release-only).
  await bootStep('restart_watch', () async {
    final reports = AppScope.instance.observabilitySink;
    if (reports != null) {
      RestartWatch.instance = startRestartWatch(
        report: (message) => reports.record(
          message,
          StackTrace.empty,
          extra: const {'kind': CrashReport.kindError},
        ),
      );
    }
  }, loud: true);
  await bootStep(
    'lifecycle',
    () async => AppScope.instance.lifecycle.attach(),
    loud: true,
  );
  // rider-u17: before anything writes a preference or reads the session,
  // drop a Keychain session a previous install of the app left behind.
  if (!kIsWeb) {
    await bootStep(
      'fresh_install_reset',
      () => FreshInstallReset.run(tokens: AppScope.instance.tokens),
    );
  }
  // Before anything reads the rider's stores: a stored session of another
  // rider than the one whose data is here (an app killed while the previous
  // rider's data was being wiped) wipes again, or is signed out.
  await bootStep(
    'stored_session_owner',
    () => UserDataWipe.guardStoredSession(AppScope.instance.tokens),
  );
  if (AppEnv.current.flavor == AppFlavor.demo) {
    await bootStep('wallet.seed_demo', WalletStore.seedDemoBalance);
  }
  await bootStep(
    'reservations.hydrate',
    AppScope.instance.reservations.hydrate,
  );
  await bootStep(
    'profile.hydrate',
    AppScope.instance.profile.hydrateLocalThenServer,
  );
  // v0.11.0 §21: the kept zone list before anything asks for a zone; the
  // server's is read again (startServerReads) and on config_published doc
  // zones.
  await bootStep('zones.cached', AppScope.instance.zones.loadCached);
  // G9 live 2026-11-02: read chats stay read after a reload.
  await bootStep('chat.read_marks', ChatReadMarks.load);
  // v0.18.57 §79: the country's emergency numbers kept from the last config.
  await bootStep('emergency_numbers.restore', EmergencyNumbers.restore);
  // Contract v0.18.148 (sosPressTime): a kept SOS is sent again (same key,
  // same press time `at`); one given up on tells the rider "SOS not sent,
  // call 112", also after a restart.
  SosSender.onGivenUp = () => unawaited(SosNotSentNotice.instance.raise());
  await bootStep(
    'sos.not_sent_notice',
    () async => SosNotSentNotice.instance.attach(
      () => moveraNavigatorKey.currentContext,
      flag: const PrefsSosNotSentFlag(),
    ),
    loud: true,
  );
  await bootStep('sos.retry', () async {
    if (AppScope.instance.api.contractWire) {
      unawaited(SosSender(AppScope.instance.api).retryPending());
    }
  }, loud: true);
  // Q48 / v0.18.2 auth.firstLanguage: the saved language, else the phone's
  // language (sv, fr, en), else the start country's default; a later good
  // fix in another zone moves that default with it.
  await bootStep(
    'language.load',
    () async => AppScope.instance.language.load(
      config: AppScope.instance.riderConfig,
      zone: await currentRiderZone(),
    ),
  );
  await bootStep(
    'language.follow_device',
    () async => AppScope.instance.language.followDevice(),
    loud: true,
  );
  HomeLocationController.onGoodFix = (point) {
    final zone = RiderZones.at(point.latitude, point.longitude);
    unawaited(
      AppScope.instance.language.useZone(
        config: AppScope.instance.riderConfig,
        zone: zone,
      ),
    );
    // The settings stream follows the rider into another zone.
    final config = AppScope.instance.riderConfig;
    if (config is ApiRiderConfigRepository) {
      config.homeZoneId = zone.id;
      unawaited(config.watch(zone.id));
      unawaited(AppScope.instance.content.start(zone.id));
    }
  };
  await bootStep('rider_config', () async {
    final config = AppScope.instance.riderConfig;
    if (config is ApiRiderConfigRepository) {
      final zone = await currentRiderZone();
      config.homeZoneId = zone.id;
      config.addListener(() => unawaited(AppScope.instance.catalog.load()));
      // v0.10.0: content is read on start and on config_published (doc
      // content) from the same stream.
      config.eventTaps.add(AppScope.instance.content.onConfigEvent);
      config.eventTaps.add(AppScope.instance.zones.onConfigEvent);
      wireTripWatch(config, RiderTripWatch.instance);
    }
  }, loud: true);
  // v0.18.2 auth.beforeSignIn: the reads that need a session start now
  // only when one is stored; otherwise right after sign-in
  // (enterMoveraApp). Until then the built-in defaults stand in.
  await bootStep('server_reads', () async {
    await SignedInLoads.app.atLaunch();
  });
  // v0.18.5 legal (G1-B2): read on start, with or without a session
  // (GET /legal/{country} needs no token); this answer is the one a
  // re-accept is asked for.
  await bootStep(
    'legal.load',
    () async => unawaited(AppScope.instance.legal.load(start: true)),
    loud: true,
  );
  AppLog.info('app.start', extra: {'platform': kIsWeb ? 'web' : 'native'});
  if (_firstLoudFailure case (final error, final stack)) {
    _firstLoudFailure = null;
    Error.throwWithStackTrace(error, stack);
  }
}

/// Crash fix (rider TestFlight "Zone mismatch", Rules LAUNCH-RULE.md
/// 2026-11-24): runApp runs in the zone that made the binding
/// ([bootstrap] calls `WidgetsFlutterBinding.ensureInitialized()` in it).
/// It used to run inside its own `runZonedGuarded`, which Flutter reports
/// as a "Zone mismatch" error, and the crash catcher sent that as a crash.
/// Uncaught errors still reach the crash reports: through
/// `PlatformDispatcher.instance.onError` and `FlutterError.onError`, both
/// set in `_bootSteps` before the first screen.
@visibleForTesting
void runFirstScreen(void Function() show) => show();

void _showFirstScreen() {
  runFirstScreen(() {
    runApp(const MoveraApp());
    _pushCoordinator ??= PushCoordinator(
      push: AppScope.instance.push,
      openRide: openRideFromNotification,
      openSupport: openSupportTicketFromNotification,
      openRefund: openRefundFromNotification,
      // v0.18.228 (debtWallet.notices): card debt notices open the Wallet.
      openWallet: openWalletFromNotification,
      // v0.18.195: the one-time Face ID push opens the Face ID choice screen.
      openFaceId: () =>
          openBiometricChoiceFromPush(moveraNavigatorKey.currentContext),
      openNotifications: _openNotificationsFromPush,
    );
    startPushAfterFirstFrame(
      startCoordinator: _pushCoordinator!.start,
      registerExisting: _registerExistingPushSession,
    );
    // Load time (audit F8): routine log lines held at start go out a few
    // seconds after the first screen is up, not while it downloads.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer(const Duration(seconds: 3), () {
        AppScope.instance.observabilitySink?.releaseRoutine();
      });
    });
  });
}
