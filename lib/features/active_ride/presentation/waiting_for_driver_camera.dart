part of 'waiting_for_driver.dart';

/// D-016: how long the driver marker eases towards a new fix. Following the
/// actual interval between fixes (clamped) removes the move-then-stall rhythm
/// a fixed short ease produced at a 2–3 s fix cadence.
@visibleForTesting
Duration driverEaseDuration(Duration? sinceLastFix) {
  const fallback = Duration(milliseconds: 900);
  const shortest = Duration(milliseconds: 400);
  const longest = Duration(milliseconds: 4000);
  if (sinceLastFix == null || sinceLastFix <= Duration.zero) return fallback;
  if (sinceLastFix < shortest) return shortest;
  if (sinceLastFix > longest) return longest;
  return sinceLastFix;
}

/// rider-u58: whether the driver car eases between fixes. On web every
/// marker update makes google_maps_flutter_web convert the car icon to a
/// new blob URL that is never revoked, so a ~20 fps ease for the whole
/// trip leaked thousands of blobs an hour; there the car moves once per
/// fix instead. Native platforms keep the D-016 ease.
@visibleForTesting
bool driverMarkerEases = !kIsWeb;

/// Rider job 3 (Fable step 2d): the trip map's framing of [driver] and
/// [target] for a sheet of [sheet] px, exact (viewportBoundsFor): the top
/// buttons ([topInset] + 8 + 48) and the sheet are covered, the full stop
/// keeps the [middle] stop's framing, room is kept for the pins (65 / 80 /
/// 65 / 6). Pass to fitBounds with the returned padding (0).
({GeoPoint southwest, GeoPoint northeast, double padding}) waitingSheetFit({
  required GeoPoint driver,
  required GeoPoint target,
  required Size viewport,
  required double topInset,
  required double sheet,
  required double middle,
}) {
  final bounds = viewportBoundsFor(
    points: [driver, target],
    viewport: viewport,
    covered: EdgeInsets.only(
      top: topInset + waitingTopButtons,
      bottom: math.min(sheet, middle),
    ),
    markerRoom: const EdgeInsets.fromLTRB(65, 80, 65, 6),
  );
  return (southwest: bounds.southwest, northeast: bounds.northeast, padding: 0);
}

/// The safety button row over the trip map under the status bar
/// (top + 8, about 48 tall).
const double waitingTopButtons = 8 + 48;
