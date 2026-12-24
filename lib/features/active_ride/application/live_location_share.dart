import 'dart:async';

import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

export 'package:movera_rider/core/realtime/live_location_frames.dart';

/// RIDER-PLACE-ACCURACY (Fable 1 point 3, Fable 2 point 4): a fix less
/// sure than this is never sent: the driver would see a place hundreds of
/// metres off as if it were exact. The server takes `accuracyM` 0 to 5000
/// (src/trips/routes.ts LiveLocationBody).
const double maxShareAccuracyMeters = 100;

/// LOC-6c (L's find on 2998f58a): whether [accuracy] is a real width the
/// rider's place may go out with: a number above 0 and at most
/// [maxShareAccuracyMeters]. A phone that does not know the width says 0
/// (or a negative number, or nothing); such a place could be anywhere.
bool isShareableAccuracy(double? accuracy) =>
    accuracy != null &&
    accuracy.isFinite &&
    accuracy > 0 &&
    accuracy <= maxShareAccuracyMeters;

enum LiveShareStop {
  /// `409 live_location_off`: the zone's switch is off.
  zoneOff,

  /// `409 live_location_not_active`: the ride is over (or not accepted).
  rideOver,
}

/// Sends this phone's point while the rider's "Share my location" switch is
/// on: `PUT /trips/{tripId}/live-location` every [every] (5–10 s, the
/// zone's `liveLocation.sendEverySeconds`), only while the ride screen is
/// open (the screen calls [start] / [stop]). Server CPU is the launch
/// bottleneck, so never faster; a 429 just waits for the next tick.
class LiveLocationSender {
  LiveLocationSender({
    required ApiClient api,
    required this.tripId,
    required this.position,
    this.accuracyMeters,
    this.every = const Duration(seconds: 8),
    this.onStopped,
  }) : _api = api;

  final ApiClient _api;
  final String tripId;
  final Duration every;

  /// The phone's current fix (null: none now, the tick is skipped).
  final Future<GeoPoint?> Function() position;

  /// The accuracy (m) of the point [position] just gave, read right after
  /// it. Sent as `accuracyM`. LOC-6c: a tick sends nothing unless it is a
  /// real width ([isShareableAccuracy]): none (no reader, null), 0 (the
  /// phone does not know it), negative, not a number, or over
  /// [maxShareAccuracyMeters].
  final double? Function()? accuracyMeters;
  final void Function(LiveShareStop why)? onStopped;

  Timer? _timer;
  bool _sending = false;

  /// LOC-7B: ticks in a row that got no answer from the server (no network,
  /// no place to send, an error). Each 2xx sets it back to 0: the server
  /// only takes the place from accept to pickup, so an answer says the ride
  /// is still there. The screen stops sharing in the background when this
  /// has gone on for too long ([RideLocationTools.unknownRideLimit]).
  int unanswered = 0;

  bool get running => _timer != null;

  String get _path =>
      '/api/v1/trips/${Uri.encodeComponent(tripId)}/live-location';

  /// Sends one point now, then every [every].
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(every, (_) => unawaited(tick()));
    unawaited(tick());
  }

  /// Stops the timer and tells the other side once (`sharing: false`).
  Future<void> stop({bool tellServer = true}) async {
    final was = _timer != null;
    _timer?.cancel();
    _timer = null;
    if (!was || !tellServer) return;
    try {
      await _api.put(_path, body: {'sharing': false});
    } catch (_) {
      // The other side drops a point older than 3 × every anyway.
    }
  }

  /// One send (public for tests).
  Future<void> tick() async {
    if (_sending) return;
    _sending = true;
    try {
      final at = await position();
      if (at == null || _timer == null) {
        unanswered++;
        return;
      }
      final accuracy = accuracyMeters?.call();
      // LOC-6c: only a real width goes out; without one the place could be
      // wider than 100 m and would read as exact.
      if (!isShareableAccuracy(accuracy)) {
        unanswered++;
        return;
      }
      await _api.put(
        _path,
        body: {
          'sharing': true,
          'lat': at.latitude,
          'lng': at.longitude,
          'accuracyM': accuracy,
        },
      );
      unanswered = 0;
    } on ApiError catch (error) {
      unanswered++;
      // LOC-7B: signed out (or the session ended) elsewhere: stop, also in
      // the background.
      final stop = error.statusCode == 401
          ? LiveShareStop.rideOver
          : switch (error.detail) {
              'live_location_off' => LiveShareStop.zoneOff,
              // Job 19: a blocked rider; the ride's own calls are closed.
              'live_location_not_active' ||
              'account_suspended' => LiveShareStop.rideOver,
              _ => null,
            };
      if (stop != null) {
        await this.stop(tellServer: false);
        onStopped?.call(stop);
      }
    } catch (_) {
      // Network: the next tick tries again.
      unanswered++;
    } finally {
      _sending = false;
    }
  }
}

/// Makes the [LiveLocationSender] of a trip (the screen gets this, not the
/// API client: presentation never imports the API client, guard_test).
typedef LiveLocationSenders =
    LiveLocationSender Function({
      required String tripId,
      required Duration every,
      required Future<GeoPoint?> Function() position,
      double? Function()? accuracyMeters,
      void Function(LiveShareStop why)? onStopped,
    });

/// The live senders of [api].
LiveLocationSenders liveLocationSenders(ApiClient api) =>
    ({
      required String tripId,
      required Duration every,
      required Future<GeoPoint?> Function() position,
      double? Function()? accuracyMeters,
      void Function(LiveShareStop why)? onStopped,
    }) => LiveLocationSender(
      api: api,
      tripId: tripId,
      every: every,
      position: position,
      accuracyMeters: accuracyMeters,
      onStopped: onStopped,
    );
