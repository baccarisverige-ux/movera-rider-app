import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/web/rider_map_bridge.dart';
import 'package:movera_rider/core/web/web_gpu.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/rider_trip_watch.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';

class AppLifecycleObserver with WidgetsBindingObserver {
  AppLifecycleObserver({
    RiderZonesController? zones,
    ApiRiderConfigRepository? config,
  }) : _zonesSeam = zones,
       _configSeam = config;

  final RiderZonesController? _zonesSeam;
  final ApiRiderConfigRepository? _configSeam;

  void attach() => WidgetsBinding.instance.addObserver(this);

  void detach() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On the web: how many Google maps the page holds and whether the
    // browser has taken WebGL contexts away, next to every foreground /
    // background change, so a blank screen or a reload on the phone can be
    // read against them (docs/web-lifecycle-investigation.md).
    final maps = RiderMapBridge.stats();
    final gpu = webGlContextEvents();
    AppLog.info(
      'app.lifecycle',
      extra: {
        'state': state.name,
        if (maps != null) 'liveMaps': maps.live,
        if (maps != null) 'createdMaps': maps.created,
        if (maps != null) 'recycledMaps': maps.recycled,
        if (gpu.lost > 0) 'webglLost': gpu.lost,
        if (gpu.restored > 0) 'webglRestored': gpu.restored,
      },
    );
    switch (state) {
      case AppLifecycleState.resumed:
        RideSnapshotStore.read().then((snapshot) {
          AppLog.info(
            'app.resume.refresh',
            extra: {'ride': snapshot?.status.name ?? 'none'},
          );
        });
        // RIDER-KEYCHAIN: a pair the Keychain refused is written now; a
        // notification open held while the session was unreadable is
        // performed once the gate has looked again.
        final tokens = AppScope.instance.tokens;
        if (tokens is SecureTokenStore) unawaited(tokens.retryUnsaved());
        unawaited(
          RideRestoreCoordinator.instance.resumeIfNeeded().then(
            (_) => replayHeldNotificationOpen(),
          ),
        );
        // v0.18.32 P21 (bookedRideSeen.pollFallback): Home polls again.
        if (AppScope.instance.api.contractWire) RiderTripWatch.instance.start();
        // v0.18.5 legal.read: again when the app comes back (no stream
        // event carries it).
        unawaited(AppScope.instance.legal.load());
        // Owner 2026-11-10 (§21): the kept zone list is read again too, so a
        // zone opened while the app was away is not missed.
        unawaited((_zonesSeam ?? AppScope.instance.zones).refresh());
        // D2 (R11-23): the settings stream reconnects too (its backoff is
        // kept when a reconnect is already waiting).
        final config = _configSeam ?? AppScope.instance.riderConfig;
        if (config is ApiRiderConfigRepository) {
          unawaited(config.resumeWatch());
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // Owner 2026-11-07 (S5): on the web a blur is `inactive`, often with
        // no `resumed` after it; the Home poll that opens a booked ride keeps
        // running then. Hidden / paused / detached stop it.
        if (state != AppLifecycleState.inactive) {
          RiderTripWatch.instance.stop();
        }
        RideSnapshotStore.touchCurrent().catchError((Object error) {
          AppLog.error(
            'app.lifecycle.persist_failed',
            extra: {'reason': error.toString()},
          );
        });
    }
  }
}
