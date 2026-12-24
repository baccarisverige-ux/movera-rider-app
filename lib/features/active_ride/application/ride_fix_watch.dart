import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// One GPS fix: the point and its accuracy (m).
typedef RideFix = ({GeoPoint point, double? accuracyMeters});

/// The rider's place while the driver comes, also with the app away. Runs
/// only while sharing is on.
abstract interface class RideFixWatch {
  bool get running;

  /// Starts it. Only while the app is in front.
  void start();
  void stop();

  /// The app is in front again: a watch that went quiet starts again.
  void back();

  /// The newest fix, when it is new enough; null: none.
  Future<RideFix?> latest();
}

/// [RideFixWatch] on the phone; null in a browser, which has no place once
/// its page is hidden (sharing pauses there and comes back, decision 274).
RideFixWatch? phoneRideFixWatch() => kIsWeb ? null : PhoneRideFixWatch();

class PhoneRideFixWatch implements RideFixWatch {
  PhoneRideFixWatch([this._repo = const LocationRepository()]);

  final LocationRepository _repo;
  StreamSubscription<Position>? _sub;
  RideFix? _last;
  DateTime? _heardAt;

  /// The phone gives a place every 1 to 5 s; an older one is not "now".
  static const newest = Duration(seconds: 12);

  @override
  bool get running => _sub != null;

  @override
  void start() {
    if (_sub != null) return;
    final l10n = L10n.current;
    _sub =
        LocationRepository.ridePositionStream(
          noticeTitle: l10n.liveShareNoticeTitle,
          noticeText: l10n.liveShareNoticeBody,
        ).listen((at) {
          // iOS first gives the place it kept from earlier.
          if (defaultTargetPlatform == TargetPlatform.iOS &&
              DateTime.now().difference(at.timestamp) > newest) {
            return;
          }
          _heardAt = DateTime.now();
          _last = (
            point: GeoPoint(at.latitude, at.longitude),
            accuracyMeters: at.accuracy,
          );
        });
  }

  @override
  void stop() {
    if (_sub == null) return;
    unawaited(_sub?.cancel());
    _sub = null;
    _last = null;
    _heardAt = null;
    LocationRepository.closeRidePositionStream();
  }

  bool get _quiet {
    final at = _heardAt;
    return at == null || DateTime.now().difference(at) > newest;
  }

  @override
  void back() {
    if (_sub != null && _quiet) LocationRepository.reopenRidePositionStream();
  }

  @override
  Future<RideFix?> latest() async {
    if (_sub == null || _quiet) return null;
    // Precise switched off meanwhile: as `currentRideFix`.
    if (await _repo.isApproximateOnly()) return null;
    return _last;
  }
}
