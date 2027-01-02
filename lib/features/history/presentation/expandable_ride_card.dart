import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/history/presentation/ride_card_look.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// RIDES-EXPAND (owner 2026-12-10): a trip's length and time, for the pill
/// on the expanded card's map. Either may be unknown.
class RideRouteSummary {
  const RideRouteSummary({this.meters, this.seconds});

  final int? meters;
  final int? seconds;

  /// The length along [path]'s points (pickup, stops and drop-off when it
  /// has no line). Null when there is nothing to measure.
  static int? metersAlong(TripPath? path) {
    if (path == null) return null;
    final points = path.points.length >= 2
        ? path.points
        : [path.pickup, ...path.stops, path.dropoff];
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += _meters(points[i - 1], points[i]);
    }
    return total > 0 ? total.round() : null;
  }

  static double _meters(GeoPoint a, GeoPoint b) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(b.latitude - a.latitude);
    final dLng = rad(b.longitude - a.longitude);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.latitude)) *
            math.cos(rad(b.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return r * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  /// "36.8 km • 34 min" ("36,8 km" in Swedish and French); either part
  /// alone when the other is unknown; null when both are.
  String? label(AppLocalizations l10n) {
    final parts = <String>[
      if (meters case final m? when m > 0) '${L10n.formatDecimal(m / 1000)} km',
      if (seconds case final s? when s > 0) _duration(l10n, s),
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }

  static String _duration(AppLocalizations l10n, int seconds) {
    final minutes = math.max(1, (seconds / 60).round());
    if (minutes < 60) return l10n.durMin(minutes.toString());
    return l10n.durHMin((minutes ~/ 60).toString(), (minutes % 60).toString());
  }
}

/// RIDES-EXPAND (owner 2026-12-10): a ride in Activity > Rides that opens
/// in place. Collapsed: today's card (car, name, price, date, addresses,
/// status) with a chevron. Expanded: the ride's route on the map with its
/// length and time, the same lines, then Rebook and Get help.
class ExpandableRideCard extends StatefulWidget {
  const ExpandableRideCard({
    super.key,
    required this.ride,
    required this.expanded,
    required this.onToggle,
    required this.onRebook,
    required this.onGetHelp,
    this.pathLoader,
    this.summaryLoader,
    this.onDetails,
  });

  final Reservation ride;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onRebook;
  final VoidCallback onGetHelp;

  /// P1b (owner 2026-12-16): the "Details" badge on the map, and a tap on
  /// the map, open the trip details page. Null: no badge (as before).
  final VoidCallback? onDetails;

  /// `GET /trips/{tripId}/path` (tests give their own).
  final Future<TripPath?> Function(String tripId)? pathLoader;

  /// The trip's length and time when the app has them. Without it the pill
  /// shows the length measured along the route only.
  final Future<RideRouteSummary?> Function(String tripId)? summaryLoader;

  /// The owner's car of the ride's category (v38), on white (no grey
  /// square).
  static String carAsset(Reservation ride) =>
      RidePicture.v38AssetFor(ride.categoryId);

  @override
  State<ExpandableRideCard> createState() => _ExpandableRideCardState();
}

class _ExpandableRideCardState extends State<ExpandableRideCard> {
  int? _measured;
  RideRouteSummary? _summary;
  bool _askedSummary = false;

  String get _tripId => widget.ride.reservationId.replaceFirst('ondemand-', '');

  void _loadSummary() {
    if (_askedSummary) return;
    _askedSummary = true;
    final load = widget.summaryLoader;
    if (load == null) return;
    load(_tripId).then((s) {
      if (mounted && s != null) setState(() => _summary = s);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final expanded = widget.expanded;
    if (expanded) _loadSummary();
    return RideSilverCard(
      key: ValueKey('ride-card-tap-${ride.reservationId}'),
      onTap: widget.onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (expanded) _map(context),
          RideCardLines(
            ride: ride,
            more: expanded,
            pictureKey: const ValueKey('ride-card-car'),
            // A cancelled ride was never driven to an end: no line for it.
            under: expanded && ride.status == ReservationStatus.completed
                ? _finishedLine(context)
                : null,
            trailing: _chevron(context),
          ),
          if (expanded) _buttons(context),
        ],
      ),
    );
  }

  Widget _map(BuildContext context) {
    final summary = RideRouteSummary(
      meters: _summary?.meters ?? _measured,
      seconds: _summary?.seconds,
    );
    final label = summary.label(context.l10n);
    return Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A screen reader has the Details badge for it.
          excludeFromSemantics: true,
          onTap: widget.onDetails,
          child: PastRideRouteMap(
            key: ValueKey('ride-card-map-${widget.ride.reservationId}'),
            tripId: _tripId,
            pickup: widget.ride.pickup,
            destination: widget.ride.destination,
            height: 128,
            // The card's own corner cuts it.
            radius: 0,
            noteSide: RideCardLines.side,
            loader: widget.pathLoader,
            onPath: (path) {
              final m = RideRouteSummary.metersAlong(path);
              if (mounted && m != null) setState(() => _measured = m);
            },
          ),
        ),
        Positioned(
          left: 12,
          right: 5,
          top: 3,
          // They stand over the map: held at 2.0, and one under the other
          // when they do not fit beside each other.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 2,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                if (label != null) _routePill(label) else const SizedBox(),
                if (widget.onDetails case final open?) _detailsBadge(open),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 29 high, white, over the map: the trip's length, and Details.
  static final _pillWords = rideCardText(
    12.5,
    weight: FontWeight.w600,
    height: 15 / 12.5,
  );
  static const _pillLook = BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.all(Radius.circular(20)),
    boxShadow: [
      BoxShadow(color: Color(0x1A17181B), blurRadius: 8, offset: Offset(0, 2)),
    ],
  );

  Widget _routePill(String label) => Padding(
    padding: const EdgeInsets.only(top: 7),
    child: Container(
      key: const ValueKey('ride-card-route-pill'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: _pillLook,
      child: Text(label, style: _pillWords),
    ),
  );

  /// 7 (8 under) around the badge take the tap too: 44 high.
  Widget _detailsBadge(VoidCallback open) => Semantics(
    button: true,
    child: GestureDetector(
      key: ValueKey('ride-card-details-${widget.ride.reservationId}'),
      behavior: HitTestBehavior.opaque,
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 7, 9, 7),
          decoration: _pillLook,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.tripDetailsBadge, style: _pillWords),
              const SizedBox(width: 4),
              const RiderChevron(size: 13, width: 2.4),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _finishedLine(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 26, top: 10),
    child: Text(
      _finished(context),
      key: const ValueKey('ride-card-finished'),
      maxLines: rideCardLarge(context) ? 6 : 3,
      overflow: TextOverflow.ellipsis,
      style: RideCardWay.style,
    ),
  );

  Widget _chevron(BuildContext context) => IconButton(
    key: ValueKey('ride-card-chevron-${widget.ride.reservationId}'),
    onPressed: widget.onToggle,
    tooltip: widget.expanded
        ? context.l10n.rideCardCollapse
        : context.l10n.rideCardExpand,
    icon: AnimatedRotation(
      turns: widget.expanded ? 0.5 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: const RotatedBox(
        quarterTurns: 1,
        child: RiderChevron(size: 17, color: Color(0xFF8A8F97)),
      ),
    ),
  );

  /// TRIP END (owner 2026-12-10): where the trip finished: the address the
  /// server says it really ended at; else the drop-off, when it was not
  /// ended early; else "Ended early" (never an invented address).
  String _finished(BuildContext context) {
    final ride = widget.ride;
    final l10n = context.l10n;
    final end = ride.endPlace?.label.trim() ?? '';
    if (end.isNotEmpty) return l10n.rideCardFinishedAt(end);
    if (!ride.endedEarly) {
      return l10n.rideCardFinishedAt(ride.destination.label);
    }
    return l10n.endedEarly;
  }

  /// G7 (L-BLOCKED-SEARCH-AGAIN, the end sheets' rule): a blocked rider
  /// gets no Rebook; it follows the level while the list is open.
  Widget _buttons(BuildContext context) =>
      ValueListenableBuilder<RiderModeration>(
        valueListenable: RiderModeration.current,
        builder: (context, level, _) =>
            _buttonRow(context, rebook: !level.blocksRiding),
      );

  static Widget _mark(String file) => SvgPicture.asset(
    'assets/images/$file.svg',
    width: 17,
    height: 17,
    excludeFromSemantics: true,
  );

  Widget _buttonRow(BuildContext context, {required bool rebook}) {
    final l10n = context.l10n;
    const shape = StadiumBorder();
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 10, 17, 17),
      child: Row(
        children: [
          if (rebook) ...[
            Expanded(
              child: ButtonMinHeight(
                height: 44,
                child: ElevatedButton.icon(
                  key: ValueKey(
                    'ride-card-rebook-${widget.ride.reservationId}',
                  ),
                  onPressed: widget.onRebook,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: RiderLook.ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    elevation: 0,
                    shape: shape,
                  ),
                  icon: _mark('ride_again'),
                  label: Text(
                    l10n.rebook,
                    style: rideCardText(
                      14.5,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(22)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x1217181B),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: ButtonMinHeight(
                height: 44,
                child: TextButton.icon(
                  key: ValueKey('ride-card-help-${widget.ride.reservationId}'),
                  onPressed: widget.onGetHelp,
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFECEEF1)),
                    foregroundColor: RiderLook.ink,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: shape,
                  ),
                  icon: _mark('ride_help'),
                  label: Text(
                    l10n.rideCardGetHelp,
                    style: rideCardText(14.5, weight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
