// Owner 2026-12-12 (rider dot, TestFlight 113 "I can't see the arc"): the
// phone's compass on iOS and Android through flutter_compass. iOS reads
// CLHeading (as Apple Maps does; true north when location is on), Android
// the rotation-vector sensor. No extra permission on either.
//
// Elsewhere on the VM (tests, desktop) there is no compass: it behaves as
// device_heading_stub.dart, which stays for those builds (Rule 21). The web
// keeps DeviceOrientation (device_heading_web.dart).
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_compass/flutter_compass.dart';

/// Whether this platform has a compass source at all.
bool get headingTrackingSupported => Platform.isIOS || Platform.isAndroid;

StreamSubscription<CompassEvent>? _subscription;
double? _latest;

/// Starts listening to the compass. False when the platform has none; a
/// phone without the sensor gives null headings (no arc).
Future<bool> startHeadingTracking() async {
  if (!headingTrackingSupported) return false;
  if (_subscription != null) return true;
  try {
    final events = FlutterCompass.events;
    if (events == null) return false;
    _subscription = events.listen(
      (event) => _latest = normaliseCompassHeading(event.heading),
      onError: (Object _) => _latest = null,
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// The latest compass heading in degrees (0 = north, clockwise), or null.
double? currentHeading() => _latest;

void stopHeadingTracking() {
  _subscription?.cancel();
  _subscription = null;
  _latest = null;
}

/// No prompt: the compass needs no permission on iOS or Android.
void armHeadingPrompt() {}

/// [degrees] in 0..360, or null when it is missing or not a number.
double? normaliseCompassHeading(double? degrees) {
  if (degrees == null || !degrees.isFinite) return null;
  return (degrees % 360 + 360) % 360;
}
