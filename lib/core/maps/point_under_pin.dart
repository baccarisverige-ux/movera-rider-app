import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

// The one rule for a pin that stands still while the map moves under it:
// the point that is saved, and whose address is shown, is the ground under
// the pin's tip, never the camera's own centre (unless the pin stands there).
// The screen says how far the tip is above the middle of its map box; the
// map is flat and north is up.

/// The map point [pixelsAboveCentre] above the camera [target] on screen,
/// at [zoom] (Web Mercator). The map fills the screen like every other map
/// screen; the pin sits a third of the way down, so the pickup is this far
/// north of the camera centre. Works the same on phones and on the web.
LatLng setPickupPointAbove(
  LatLng target,
  double zoom,
  double pixelsAboveCentre,
) {
  final metersPerPixel =
      156543.03392 *
      math.cos(target.latitude * math.pi / 180) /
      math.pow(2, zoom);
  final degreesPerPixel = metersPerPixel / 111320.0;
  return LatLng(
    (target.latitude + pixelsAboveCentre * degreesPerPixel).clamp(-85.0, 85.0),
    target.longitude,
  );
}

/// The camera centre that puts [pickup] at the pin (see above).
LatLng setPickupCameraFor(
  LatLng pickup,
  double zoom,
  double pixelsAboveCentre,
) {
  final metersPerPixel =
      156543.03392 *
      math.cos(pickup.latitude * math.pi / 180) /
      math.pow(2, zoom);
  final degreesPerPixel = metersPerPixel / 111320.0;
  return LatLng(
    (pickup.latitude - pixelsAboveCentre * degreesPerPixel).clamp(-85.0, 85.0),
    pickup.longitude,
  );
}
