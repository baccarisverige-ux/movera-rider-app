import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// The rider's place while their driver comes, also with the phone locked or
/// another app in front (owner 2026-12-24: asked once, then always on). The
/// same way as the driver app's `DriverLocationService.onlineSettings`:
/// Android runs geolocator's location foreground service with its notice, iOS
/// keeps the "while using" session with the blue indicator. Never "Always".
///
/// Only `LocationRepository` opens it. The phone has ONE native position
/// stream for all listeners, and the first one's settings count. So:
///  * while Home's own stream still lives this one waits for it to go (else
///    it would stop in the background);
///  * who asks for a stream meanwhile hears this one, and is told "done" when
///    it closes, so nobody keeps the notice or the blue indicator alive.
abstract final class RidePositionStream {
  /// The last stream made for a screen in front (Home).
  static Stream<Position>? front;

  static StreamController<Position>? _out;
  static StreamSubscription<Position>? _native;
  static Timer? _retry;
  static LocationSettings? _settings;

  /// The running stream; null: none.
  static Stream<Position>? get running => _out?.stream;

  /// How long until it looks again (Home's stream still there, or an error).
  static const retryAfter = Duration(seconds: 2);

  /// Opens the stream; an open one is closed first. Only while the app is in
  /// front: neither system lets it start from the background.
  static Stream<Position> open(LocationSettings settings) {
    close();
    final out = _out = StreamController<Position>.broadcast();
    _settings = settings;
    _listen();
    return out.stream;
  }

  static void _listen() {
    _retry?.cancel();
    _retry = null;
    final out = _out;
    final settings = _settings;
    if (out == null || settings == null || out.isClosed) return;
    final Stream<Position> native;
    try {
      native = Geolocator.getPositionStream(locationSettings: settings);
    } catch (error) {
      _failed(error);
      return;
    }
    if (identical(native, front)) {
      _retry = Timer(retryAfter, _listen);
      return;
    }
    _native = native.listen(
      (at) {
        if (identical(out, _out) && !out.isClosed) out.add(at);
      },
      onError: (Object error) {
        if (identical(out, _out)) _failed(error);
      },
    );
  }

  /// Location switched off, the permission gone, a phone without it: the
  /// native stream is let go. [reopen] starts it again when the app is back.
  /// On the iPhone it is kept: an error there (no network for a moment) does
  /// not end the updates, and a new one could not start with the app away.
  static void _failed(Object error) {
    AppLog.warning(
      'ride.share_location.stream_failed',
      extra: {'error': error.runtimeType.toString()},
    );
    if (defaultTargetPlatform == TargetPlatform.iOS) return;
    unawaited(_native?.cancel());
    _native = null;
  }

  /// The app is in front again and the stream was quiet: a new native one.
  static void reopen() {
    if (_out == null) return;
    unawaited(_native?.cancel());
    _native = null;
    _listen();
  }

  static void close() {
    _retry?.cancel();
    _retry = null;
    unawaited(_native?.cancel());
    _native = null;
    _settings = null;
    final out = _out;
    _out = null;
    unawaited(out?.close());
  }

  /// The white status-bar icon (`res/drawable/ic_stat_share.xml`); without it
  /// the plugin shows the launcher icon as a grey square.
  static const statusBarIcon = AndroidResource(name: 'ic_stat_share');

  /// The settings for [platform], as the driver app's.
  static LocationSettings settingsFor({
    required TargetPlatform platform,
    required String noticeTitle,
    required String noticeText,
  }) => switch (platform) {
    TargetPlatform.android => AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: ForegroundNotificationConfig(
        notificationTitle: noticeTitle,
        notificationText: noticeText,
        notificationChannelName: noticeTitle,
        notificationIcon: statusBarIcon,
        setOngoing: true,
        enableWakeLock: true,
      ),
    ),
    TargetPlatform.iOS || TargetPlatform.macOS => AppleSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      activityType: ActivityType.other,
      pauseLocationUpdatesAutomatically: false,
      allowBackgroundLocationUpdates: true,
      showBackgroundLocationIndicator: true,
    ),
    _ => const LocationSettings(accuracy: LocationAccuracy.high),
  };
}
