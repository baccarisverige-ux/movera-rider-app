import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/l10n/l10n.dart';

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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('ride-card-tap-${ride.reservationId}'),
          onTap: widget.onToggle,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kReservationLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (expanded) _map(context),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: _lines(context),
                ),
                if (expanded) _buttons(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _map(BuildContext context) {
    final summary = RideRouteSummary(
      meters: _summary?.meters ?? _measured,
      seconds: _summary?.seconds,
    );
    final label = summary.label(context.l10n);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onDetails,
            child: PastRideRouteMap(
              key: ValueKey('ride-card-map-${widget.ride.reservationId}'),
              tripId: _tripId,
              pickup: widget.ride.pickup,
              destination: widget.ride.destination,
              height: 156,
              loader: widget.pathLoader,
              onPath: (path) {
                final m = RideRouteSummary.metersAlong(path);
                if (mounted && m != null) setState(() => _measured = m);
              },
            ),
          ),
          if (widget.onDetails case final open?)
            Positioned(right: 10, top: 10, child: _detailsBadge(open)),
          if (label != null)
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                key: const ValueKey('ride-card-route-pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  label,
                  style: reservationText(12.5, weight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _detailsBadge(VoidCallback open) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    elevation: 2,
    shadowColor: const Color(0x33000000),
    child: InkWell(
      key: ValueKey('ride-card-details-${widget.ride.reservationId}'),
      borderRadius: BorderRadius.circular(20),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.tripDetailsBadge,
              style: reservationText(12.5, weight: FontWeight.w600),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: kReservationInk,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _lines(BuildContext context) {
    final ride = widget.ride;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                height: 36,
                child: ColoredBox(
                  color: Colors.white,
                  child: Image.asset(
                    ExpandableRideCard.carAsset(ride),
                    key: const ValueKey('ride-card-car'),
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.directions_car_filled_rounded,
                      color: kReservationMuted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  rideNameFor(ride.categoryName),
                  style: reservationText(15, weight: FontWeight.w700),
                ),
              ),
              Text(
                ReservationFormat.price(ride),
                style: reservationText(14, weight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          ReservationFormat.historyWhen(ride),
          style: reservationText(13, color: kReservationMuted),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Text(
            '${ride.pickup.label} → ${ride.destination.label}',
            maxLines: widget.expanded ? 4 : 2,
            overflow: TextOverflow.ellipsis,
            style: reservationText(13.5, weight: FontWeight.w500, height: 1.35),
          ),
        ),
        // A cancelled ride was never driven to an end: no line for it.
        if (widget.expanded && ride.status == ReservationStatus.completed) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              _finished(context),
              key: const ValueKey('ride-card-finished'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: reservationText(
                13.5,
                weight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            if (ReservationFormat.historyStatus(ride) case final status?)
              ReservationHistoryStatusChip(label: status)
            else
              ReservationDriverBadge(ride: ride),
            const Spacer(),
            IconButton(
              key: ValueKey('ride-card-chevron-${ride.reservationId}'),
              onPressed: widget.onToggle,
              tooltip: widget.expanded
                  ? l10n.rideCardCollapse
                  : l10n.rideCardExpand,
              icon: AnimatedRotation(
                turns: widget.expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: kReservationInk,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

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

  Widget _buttonRow(BuildContext context, {required bool rebook}) {
    final l10n = context.l10n;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Row(
        children: [
          if (rebook) ...[
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 46),
                child: ElevatedButton.icon(
                  key: ValueKey(
                    'ride-card-rebook-${widget.ride.reservationId}',
                  ),
                  onPressed: widget.onRebook,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kReservationCta,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: shape,
                  ),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: Text(
                    l10n.rebook,
                    style: reservationText(
                      14,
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: TextButton.icon(
                key: ValueKey('ride-card-help-${widget.ride.reservationId}'),
                onPressed: widget.onGetHelp,
                style: TextButton.styleFrom(
                  backgroundColor: kReservationSoft,
                  foregroundColor: kReservationInk,
                  shape: shape,
                ),
                icon: const Icon(Icons.help_outline_rounded, size: 18),
                label: Text(
                  l10n.rideCardGetHelp,
                  style: reservationText(14, weight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
