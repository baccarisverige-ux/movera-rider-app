import 'package:flutter/material.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'ride_details_style.dart';

/// c4 route block: a small dot (pickup), a hairline, small hollow dots
/// (stops), a small square (drop-off); ONE "Edit" link on the drop-off
/// line (owner 2026-12-19) and "+ Add stop" under the block.
///
/// Edit opens the route screen ([onEditDestination]), where the pickup,
/// the drop-off and the stops change; that screen itself locks the pickup
/// once a driver has accepted. Without [onEditDestination] (route changes
/// off) the same link opens [onEditPickup] (the pickup move), so that
/// action stays reachable.
class RideDetailsRoute extends StatelessWidget {
  const RideDetailsRoute({
    super.key,
    required this.pickupAddress,
    required this.destinationAddress,
    this.stops = const <RouteStop>[],
    this.onEditPickup,
    this.onEditDestination,
    this.onAddStop,
  });

  final String pickupAddress;
  final String destinationAddress;
  final List<RouteStop> stops;
  final VoidCallback? onEditPickup;
  final VoidCallback? onEditDestination;
  final VoidCallback? onAddStop;

  @override
  Widget build(BuildContext context) {
    final points = <Widget>[
      _Point(
        key: const ValueKey('ride-details-pickup'),
        mark: _Mark.dot,
        address: pickupAddress,
      ),
      for (var i = 0; i < stops.length; i++)
        _Point(
          key: ValueKey('ride-details-stop-$i'),
          mark: _Mark.stop,
          label: context.l10n.stopNumber('${i + 1}'),
          address: stops[i].address,
        ),
      _Point(
        key: const ValueKey('ride-details-destination'),
        mark: _Mark.square,
        address: destinationAddress,
        onEdit: onEditDestination ?? onEditPickup,
        editKey: onEditDestination != null
            ? const ValueKey('ride-details-edit-destination')
            : const ValueKey('ride-details-edit-pickup'),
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
                style: RideDetailsStyle.link(),
              ),
            ),
          ),
      ],
    );
  }
}

enum _Mark { dot, stop, square }

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('ride-details-route-line'),
    width: 1,
    height: RideDetailsStyle.routeLine,
    margin: const EdgeInsetsDirectional.only(start: 4.5),
    color: RideDetailsStyle.label.withValues(alpha: 0.5),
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

  final _Mark mark;
  final String address;
  final String? label;
  final VoidCallback? onEdit;
  final Key? editKey;

  @override
  Widget build(BuildContext context) {
    final icon = switch (mark) {
      _Mark.dot => Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: RideDetailsStyle.ink,
          shape: BoxShape.circle,
        ),
      ),
      _Mark.stop => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: RideDetailsStyle.ink, width: 1.5),
        ),
      ),
      _Mark.square => Container(
        width: 8,
        height: 8,
        color: RideDetailsStyle.ink,
      ),
    };
    return Row(
      children: [
        SizedBox(width: 10, child: Center(child: icon)),
        const SizedBox(width: textInset - 10),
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
                  style: RideDetailsStyle.link(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
