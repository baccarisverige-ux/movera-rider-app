import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/maps/fit_in_rect.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The strip of map above the fully opened sheet, under the status bar.
// RIDER-CHOOSE-RIDE-V38: 108 (was 52): FULL = H - status bar - 108 (704 at 402x874).
/// New rider design (owner 2027-01-02, 08b-category-full.png): fully up, the
/// sheet stands just under the top box (121 on a 402 x 874 iPhone).
const double selectRideFullTopGap = 62;

/// How far the top box stands under the safe area's top.
const double selectRideTopBoxGap = 11;

/// The expanded ride sheet's height. D-009 kept a third of the map above it;
/// owner round 2 asked for it near the top instead, with the address bar
/// sliding away (large text still gets the full height it needs).
double selectRideMaxSheetHeight(MediaQueryData media) {
  // UI-1: the upper bound must never fall below the lower one, or clamp
  // throws on screens shorter than 625 px.
  final minH = (348 + media.padding.bottom).clamp(
    300.0,
    math.max(300.0, media.size.height * 0.48),
  );
  final largeText = media.textScaler.scale(1) >= 1.6;
  // Owner round 2 (replaces D-009's third of the screen): fully up, the
  // sheet goes near the top like the other ride apps. New rider design: it
  // stops under the top box, which stays.
  final topClearance = largeText ? 0.0 : selectRideFullTopGap;
  final maxH = media.size.height - media.padding.top - topClearance;
  return maxH < minH + 64 ? minH + 64 : maxH;
}

/// D-009: bounds that frame [pickup] and [destination] (and the road's
/// [route] points) in the part of a [mapWidth] x [mapHeight] map that the
/// sheet ([bottomObstruction] px at the bottom) and the address bar
/// ([topObstruction] px at the top) leave free, with room for the pins and
/// their time bubbles ([selectRideMarkerRoom]).
///
/// Rider job 3 (Fable step 2a): exact landing. The bounds are the whole
/// map's view ([viewportBoundsFor]); pass them to fitBounds with the
/// returned padding (0). The caller passes the sheet height of the stop
/// it frames for; the full stop uses the middle stop's (see
/// select_ride.dart).
({GeoPoint southwest, GeoPoint northeast, double padding}) selectRideCameraFit({
  required GeoPoint pickup,
  required GeoPoint destination,
  required double mapWidth,
  required double mapHeight,
  required double bottomObstruction,
  double topObstruction = 0,
  List<GeoPoint> route = const [],
}) {
  final bounds = viewportBoundsFor(
    points: [pickup, destination, ...route],
    viewport: Size(mapWidth, mapHeight),
    covered: EdgeInsets.only(
      top: math.max(topObstruction, 0.0),
      bottom: math.max(bottomObstruction, 0.0),
    ),
    markerRoom: selectRideMarkerRoom,
  );
  return (
    southwest: bounds.southwest,
    northeast: bounds.northeast,
    padding: 0.0,
  );
}

/// Rider job 3 (Fable): the sheet height the camera frames for at a stop
/// of [sheet] px. The full stop has no framing of its own: it keeps the
/// middle stop's, so middle <-> full sends no camera command.
double selectRideFramingSheet({
  required double sheet,
  required double middle,
}) => math.min(sheet, middle);

/// Plan job 11: the map goes with the sheet in every frame. Off: one flight
/// per stop, as before (Rule 21). The web keeps the flight until the way
/// with the sheet is measured in a browser.
bool selectRideMapFollowsSheet = !kIsWeb;

/// Room a pin needs around its ground point: the time bubble above it
/// (RouteTimeMarker, anchor 0.94: "Arrive by 23:48" about 130 x 80 with the
/// pin; "8 min" about 57 x 79), so 65 each side, 80 above, 6 below.
const EdgeInsets selectRideMarkerRoom = EdgeInsets.fromLTRB(65, 80, 65, 6);

/// Room kept around the route on Select Ride: the time bubble above a pin
/// is about 110 px wide and 56 px tall, so half its width plus a margin.
const double selectRideEdgePadding = 76;

/// Rough trip minutes from the straight-line distance, until the server sends
/// the route duration (LATER_JOB B4): ×1.35 for roads, 40 km/h average.
int estimatedTripMinutes(GeoPoint from, GeoPoint to) =>
    estimatedRouteMinutes(from, const [], to);

/// [estimatedTripMinutes] over pickup → each of [stops] in order →
/// destination (rider-u60: a stop the rider added moves the arrival).
int estimatedRouteMinutes(GeoPoint from, List<GeoPoint> stops, GeoPoint to) {
  final points = [from, ...stops, to];
  var km = 0.0;
  for (var i = 1; i < points.length; i++) {
    km += _greatCircleKm(points[i - 1], points[i]);
  }
  return math.max(3, (km * 1.35 / 40 * 60).round());
}

double _greatCircleKm(GeoPoint from, GeoPoint to) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(to.latitude - from.latitude);
  final dLng = rad(to.longitude - from.longitude);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(from.latitude)) *
          math.cos(rad(to.latitude)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

/// "23:48"
String clockTime(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Job 7 idea 2: the top of the map the Choose your ride bar covers, under
/// the status bar: [selectRideTopBoxGap] above the bar, the bar, and 18 for its
/// shadow. Until the bar is measured (first frame) a 50 bar.
double selectRideTopObstruction(double? barHeight) =>
    selectRideTopBoxGap + (barHeight ?? 50) + 18;

/// RIDER-CHOOSE-RIDE-V38: the sheet's snap. CHOOSE-RIDE-REDESIGN R-5:
/// 420 ms (was 300), an ease-out cubic that never overshoots. The sheet's
/// snap and the camera move that goes with it both read these two, so they
/// land together. Local: the shared Home motion is unchanged.
// Plan job 11 (owner 2026-12-22): a spring from the finger's speed (was
// 420 ms, easeOutCubic, whatever the finger did).
// New rider design (owner 2027-01-02): as soft as in his film, measured
// frame by frame (category.mp4: 95 % there after 0.25 s, still after 0.56).
const Duration selectRideSnapDuration = Duration(milliseconds: 560);

/// The spring's own speed, per second, for [selectRideSnapDuration].
const double selectRideSnapRate = 19.5;
const Cubic selectRideSnapCurve = Curves.easeOutCubic;

/// CHOOSE-RIDE-REDESIGN R-5: what the route's two pins and the top bar's
/// two small lines say. One source: the selected row's time
/// ([_SelectRideTileLines._rowTimeFor]); owner rule: a row with no time
/// means no time on the map and in the top bar, the label only.
@immutable
class SelectRideRouteLabels {
  const SelectRideRouteLabels({
    required this.pickupPin,
    required this.dropoffPin,
    required this.pickupPinIsWord,
    required this.dropoffPinIsWord,
    required this.topBarPickup,
    required this.topBarDropoff,
  });

  /// The pickup pin's text ("6\nmin", "06:55" or the word "Pickup").
  final String pickupPin;

  /// The drop-off pin's text ("Arrive by 23:48" or the word "Drop-off").
  final String dropoffPin;

  /// The pin carries the label only (no time).
  final bool pickupPinIsWord;
  final bool dropoffPinIsWord;

  /// The top bar's small line over the pickup / drop-off address.
  final String topBarPickup;
  final String topBarDropoff;

  @override
  bool operator ==(Object other) =>
      other is SelectRideRouteLabels &&
      other.pickupPin == pickupPin &&
      other.dropoffPin == dropoffPin &&
      other.pickupPinIsWord == pickupPinIsWord &&
      other.dropoffPinIsWord == dropoffPinIsWord &&
      other.topBarPickup == topBarPickup &&
      other.topBarDropoff == topBarDropoff;

  @override
  int get hashCode => Object.hash(
    pickupPin,
    dropoffPin,
    pickupPinIsWord,
    dropoffPinIsWord,
    topBarPickup,
    topBarDropoff,
  );

  @override
  String toString() =>
      'SelectRideRouteLabels(pins: ${pickupPin.replaceAll('\n', ' ')} / '
      '$dropoffPin, top bar: $topBarPickup / $topBarDropoff)';
}

/// CHOOSE-RIDE-REDESIGN R-5: the labels for the selected row's time.
/// [minutes]: the row's pickup minutes (a ride now); [scheduledClock]: the
/// scheduled pickup's clock; neither: the row shows no time, so nothing
/// else does. [arrival] / [tripMinutes] only add the drop-off's time when
/// the row has one. [sheetDown]: the sheet rests at its low stop, so the
/// pins carry the words (the top bar keeps the time).
SelectRideRouteLabels selectRideRouteLabels(
  AppLocalizations l10n, {
  int? minutes,
  String? scheduledClock,
  String? arrival,
  int? tripMinutes,
  bool sheetDown = false,
}) {
  final pickupWord = l10n.topBarPickup;
  final dropoffWord = l10n.topBarDropoff;
  final hasTime = minutes != null || scheduledClock != null;
  final String topPickup;
  final String topDropoff;
  String? pickupTime;
  String? dropoffTime;
  if (scheduledClock != null) {
    topPickup = l10n.topBarPickupAt(scheduledClock);
    topDropoff = dropoffWord;
    pickupTime = scheduledClock;
    dropoffTime = arrival == null ? null : l10n.arriveBy(arrival);
  } else if (minutes != null) {
    topPickup = l10n.topBarPickupIn(minutes);
    topDropoff = tripMinutes == null
        ? dropoffWord
        : l10n.topBarDropoffArriveIn(minutes + tripMinutes);
    pickupTime = '$minutes\nmin';
    dropoffTime = arrival == null ? null : l10n.arriveBy(arrival);
  } else {
    topPickup = pickupWord;
    topDropoff = dropoffWord;
  }
  if (!hasTime || sheetDown) {
    pickupTime = null;
    dropoffTime = null;
  }
  return SelectRideRouteLabels(
    pickupPin: pickupTime ?? pickupWord,
    dropoffPin: dropoffTime ?? dropoffWord,
    pickupPinIsWord: pickupTime == null,
    dropoffPinIsWord: dropoffTime == null,
    topBarPickup: topPickup,
    topBarDropoff: topDropoff,
  );
}

/// CHOOSE-RIDE-REDESIGN R-5: carries the labels Choose your ride shows
/// now over its map (the pins and the top bar read the same value), so a
/// test or a widget under it reads exactly what the rider sees.
class SelectRideRouteLabelsScope extends InheritedWidget {
  const SelectRideRouteLabelsScope({
    super.key,
    required this.labels,
    required super.child,
  });

  /// Null before a ride is chosen.
  final SelectRideRouteLabels? labels;

  static SelectRideRouteLabels? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SelectRideRouteLabelsScope>()
      ?.labels;

  @override
  bool updateShouldNotify(SelectRideRouteLabelsScope oldWidget) =>
      labels != oldWidget.labels;
}

/// The Choose a ride top bar completes a short address ("Genetaleden 9")
/// with its city from the map service. Widget tests switch it off
/// (test/flutter_test_config.dart), as [SlotMotion] is: a lookup that no
/// test answers would leave the service's timers running.
abstract final class TopBarAddressLookup {
  static bool enabled = true;
}
