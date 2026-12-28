import 'package:flutter/material.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

import 'ride_details_style.dart';

/// c4 route block: the green dot (pickup), a thin line, white dots (stops),
/// the red square (drop-off); ONE "Edit" link on the drop-off
/// line (owner 2026-12-19) and "+ Add stop" under the block.
///
/// Edit opens the route screen ([onEditDestination]), where the pickup,
/// the drop-off and the stops change; that screen itself locks the pickup
/// once a driver has accepted. Without [onEditDestination] (route changes
/// off) there is NO Edit; the pickup move is the "Move pickup" row of the
/// sheet (owner 2026-12-19).
class RideDetailsRoute extends StatelessWidget {
  const RideDetailsRoute({
    super.key,
    required this.pickupAddress,
    required this.destinationAddress,
    this.stops = const <RouteStop>[],
    this.onEditDestination,
    this.onAddStop,
  });

  final String pickupAddress;
  final String destinationAddress;
  final List<RouteStop> stops;
  final VoidCallback? onEditDestination;
  final VoidCallback? onAddStop;

  @override
  Widget build(BuildContext context) {
    final points = <Widget>[
      _Point(
        key: const ValueKey('ride-details-pickup'),
        mark: RiderRoutePoint.pickup,
        address: pickupAddress,
      ),
      for (var i = 0; i < stops.length; i++)
        _Point(
          key: ValueKey('ride-details-stop-$i'),
          mark: RiderRoutePoint.stop,
          label: context.l10n.stopNumber('${i + 1}'),
          address: stops[i].address,
        ),
      _Point(
        key: const ValueKey('ride-details-destination'),
        mark: RiderRoutePoint.dropoff,
        address: destinationAddress,
        onEdit: onEditDestination,
        editKey: const ValueKey('ride-details-edit-destination'),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < points.length; i++) ...[
          if (i > 0) const _Line(),
          points[i],
        ],
        if (onAddStop != null)
          GestureDetector(
            key: const ValueKey('ride-details-add-stop'),
            behavior: HitTestBehavior.opaque,
            onTap: onAddStop,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: _Point.textInset,
                top: 14,
                bottom: 6,
              ),
              child: Text(
                '+ ${context.l10n.addStop}',
                style: RideDetailsStyle.action(),
              ),
            ),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('ride-details-route-line'),
    width: 2,
    height: RideDetailsStyle.routeLine,
    margin: const EdgeInsetsDirectional.only(start: 5),
    color: RiderLook.handle,
  );
}

class _Point extends StatelessWidget {
  const _Point({
    super.key,
    required this.mark,
    required this.address,
    this.label,
    this.onEdit,
    this.editKey,
  });

  static const double textInset = 34;

  final RiderRoutePoint mark;
  final String address;
  final String? label;
  final VoidCallback? onEdit;
  final Key? editKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        RiderRouteMark(mark),
        const SizedBox(width: textInset - RiderRouteMark.size),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null)
                Text(label!, style: RideDetailsStyle.labelText()),
              Text(
                address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RideDetailsStyle.value(),
              ),
            ],
          ),
        ),
        if (onEdit != null)
          GestureDetector(
            key: editKey,
            behavior: HitTestBehavior.opaque,
            onTap: onEdit,
            child: Semantics(
              button: true,
              label: context.l10n.changeRoute,
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: 12,
                  top: 8,
                  bottom: 8,
                ),
                child: Text(
                  context.l10n.rideDetailsEdit,
                  style: RideDetailsStyle.action(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
