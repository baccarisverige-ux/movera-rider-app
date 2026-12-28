import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Plan job 11 (owner 2026-12-22: "when you move the sheet, the map move
/// with the sheet"): the camera comes from the sheet's place, never from a
/// clock of its own. The two poses are the route's framing with the sheet
/// at its low and at its middle stop; in between they are mixed by how far
/// the sheet is.
///
/// Only the newest place counts: while the map works on one, newer ones
/// replace each other, so an old place never lands after a new one.
class SheetCameraLink {
  SheetCameraLink({
    required this.place,
    this.answerLimit = const Duration(seconds: 1),
  });

  /// Puts the camera there at once; completes when the map answered.
  final Future<void> Function(CameraPosition pose) place;

  /// A map that never answers must not hold the camera for good.
  final Duration answerLimit;

  CameraPosition? _waiting;
  CameraPosition? _asked;
  bool _busy = false;

  /// The place asked for last.
  CameraPosition? get asked => _asked;

  /// Asks for [pose]; nothing when it is where the camera was sent last.
  void show(CameraPosition pose) {
    if (pose == _asked) return;
    _asked = pose;
    _waiting = pose;
    if (!_busy) unawaited(_send());
  }

  /// Another hand moved the camera (the rider, a flight): what waits is
  /// dropped, and the next place is sent even when it was the last one.
  void release() {
    _waiting = null;
    _asked = null;
  }

  Future<void> _send() async {
    _busy = true;
    try {
      while (true) {
        final next = _waiting;
        if (next == null) break;
        _waiting = null;
        try {
          await place(next).timeout(answerLimit, onTimeout: () {});
        } catch (_) {
          // The map is gone or not laid out: the next place is a new try.
        }
      }
    } finally {
      _busy = false;
    }
  }

  /// The pose [share] of the way from [low] to [middle].
  static CameraPosition between(
    CameraPosition low,
    CameraPosition middle,
    double share,
  ) {
    if (share <= 0) return low;
    if (share >= 1) return middle;
    // The short way round, across the 180° meridian too.
    var east = middle.target.longitude - low.target.longitude;
    if (east > 180) east -= 360;
    if (east < -180) east += 360;
    return CameraPosition(
      target: LatLng(
        _latitude(
          lerpDouble(
            _mercator(low.target.latitude),
            _mercator(middle.target.latitude),
            share,
          )!,
        ),
        low.target.longitude + east * share,
      ),
      zoom: lerpDouble(low.zoom, middle.zoom, share)!,
      tilt: lerpDouble(low.tilt, middle.tilt, share)!,
      bearing: low.bearing,
    );
  }

  static double _mercator(double latitude) =>
      math.log(math.tan(math.pi / 4 + latitude * math.pi / 360));

  static double _latitude(double mercator) =>
      (2 * math.atan(math.exp(mercator)) - math.pi / 2) * 180 / math.pi;
}
