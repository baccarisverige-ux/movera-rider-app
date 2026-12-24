import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/pickup_move_controller.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Which row of the ride details the rider tapped.
enum RouteChangeEntry { pickup, destination, newStop, stop }

/// Opens "Change route" for a live ride: the rider edits the pickup (while
/// the driver is still on the way), the destination or the stops; the new
/// price is shown and confirmed before the driver is told.
///
/// Returns the updated, saved snapshot, or null when nothing changed.
Future<RideSnapshot?> openRouteChange(
  BuildContext context, {
  required RideSnapshot ride,
  required RouteChangeEntry entry,
  required bool pickupLocked,
  bool driverAccepted = false,
  RouteChangeController? controller,
  void Function(TripRouteChange change)? onProposed,
}) async {
  final changes = controller ?? await _controllerFor(ride);
  if (!context.mounted) return null;
  if (!changes.available) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          controller == null && changes.contractWire
              ? context.l10n.g7RouteChangeOff
              : context.l10n.routeChangeUnavailable,
        ),
      ),
    );
    return null;
  }
  // v0.18.9: once a driver has the trip the pickup moves only through its
  // own step (pickup move). v0.18.143 (owner 2026-11-20 "must rider can
  // change !!!!", contract onTrip.routeChange.whileSearching): while the
  // ride is still searched the pickup may move to any place.
  final lockPickup = pickupLocked || (changes.contractWire && driverAccepted);
  final places = HomePlacesController();
  await places.load();
  if (!context.mounted) return null;
  final capture = EarlyInputCapture()..start();
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final draft = await Navigator.of(context).push<Map<String, dynamic>>(
      BottomToTopTransition(
        RoutePickerPage(
          pageTitle: context.l10n.changeRoute,
          pickupAddress: ride.pickupAddress,
          destinationAddress: ride.destinationAddress,
          destinationPoint: GeoPoint(ride.destinationLat, ride.destinationLng),
          stops: [for (final stop in ride.stops) stop.address],
          stopPoints: [
            for (final stop in ride.stops)
              GeoPoint(stop.latitude, stop.longitude),
          ],
          stopsSupported: true,
          pickupLocked: lockPickup,
          driverOnTheWay: driverAccepted,
          openWithNewStop: entry == RouteChangeEntry.newStop,
          initialField: switch (entry) {
            RouteChangeEntry.pickup when !lockPickup => 'pickup',
            _ => 'destination',
          },
          finishLabel: context.l10n.done,
          capture: capture,
          here: GeoPoint(ride.pickupLat, ride.pickupLng),
          homeAddress: places.homeAddress,
          workAddress: places.workAddress,
          savedPlaces: places.savedPlaces,
          recent: places.recentAddresses,
          // rider-u40: no "Set your Home/Work" rows that do nothing here.
          onPickOnMap: ({required pickup, required address}) async {
            final start = pickup
                ? LatLng(ride.pickupLat, ride.pickupLng)
                : LatLng(ride.destinationLat, ride.destinationLng);
            final result = await ConfirmPickupSpot.open(
              context,
              initialPosition: start,
              initialAddress: address.isEmpty
                  ? (pickup ? ride.pickupAddress : ride.destinationAddress)
                  : address,
              title: pickup
                  ? context.l10n.confirmPickupSpot
                  : context.l10n.confirmDestination,
              confirmLabel: pickup
                  ? context.l10n.confirmPickup
                  : context.l10n.confirmDestination,
            );
            if (result == null) return null;
            return RoutePickerMapPick(
              address: result.address,
              point: GeoPoint(
                result.position.latitude,
                result.position.longitude,
              ),
            );
          },
          onFinish: (selection) async {
            try {
              if (changes.contractWire && !driverAccepted && !lockPickup) {
                final moved = await _smallPickupMove(ride, selection);
                if (moved != null) return {'ride': moved, 'differenceKr': 0.0};
              }
              final quote = await changes.preview(
                ride: ride,
                pickupAddress: lockPickup ? null : selection.pickup,
                pickupPoint: lockPickup ? null : selection.pickupPoint,
                destinationAddress: selection.destination,
                destinationPoint: selection.destinationPoint,
                stops: selection.stops,
                stopPoints: selection.stopPoints,
                // Q40: the trip zone's `booking.maxPickupMoveMeters`.
                maxPickupMoveMeters: driverAccepted
                    ? await _maxPickupMoveMeters(ride)
                    : null,
              );
              if (!context.mounted) return null;
              final decision = await RouteChangeSheet.confirm(
                context,
                quote: quote,
                paymentMethod: ride.paymentMethod,
                paymentMethodId: ride.paymentMethodId,
                whileSearching: !driverAccepted,
              );
              if (!decision.confirmed || !context.mounted) return null;
              if (changes.contractWire) {
                // v0.18.9: the driver answers; the route changes on accept.
                final updated = await _propose(
                  changes,
                  ride,
                  quote,
                  onProposed,
                );
                if (updated == null) return {'pending': true};
                return {'ride': updated, 'differenceKr': quote.differenceKr};
              }
              final updated = await changes.apply(
                ride: ride,
                quote: quote,
                refundTo: decision.refundTo,
              );
              await _creditWallet(
                decision.refundTo,
                quote,
                before: ride,
                after: updated,
              );
              return {
                'ride': updated,
                'refundTo': decision.refundTo,
                'differenceKr': quote.differenceKr,
              };
            } on RouteChangeException catch (error) {
              sayRouteChangeProblem(messenger, error);
              return null;
            }
          },
        ),
      ),
    );
    final updated = draft?['ride'];
    final refundTo = draft?['refundTo'];
    lastRefundDestination = refundTo is RefundDestination ? refundTo : null;
    final difference = draft?['differenceKr'];
    lastRouteDifferenceKr = difference is double ? difference : null;
    return updated is RideSnapshot ? updated : null;
  } finally {
    capture.stop();
  }
}

/// v0.18.143 (whileSearching.smallMove): only the pickup moved, and at most
/// the zone's `maxPickupMoveMeters`: the same-price pickup move
/// (`PATCH { pickup }`) as before. Null when it does not apply (or the
/// server says it is too far): the caller prices the change instead.
Future<RideSnapshot?> _smallPickupMove(
  RideSnapshot ride,
  RoutePickerSelection selection,
) async {
  final point = selection.pickupPoint;
  final id = ride.rideId;
  if (point == null || id == null) return null;
  if (!RouteChangeController.pickupMoved(ride, point)) return null;
  final sameDestination =
      selection.destination.trim() == ride.destinationAddress &&
      selection.stops.where((s) => s.trim().isNotEmpty).toList().join('|') ==
          [for (final stop in ride.stops) stop.address].join('|');
  if (!sameDestination) return null;
  final max = await _maxPickupMoveMeters(ride);
  if (PickupMoveController.check(
        bookedPickup: GeoPoint(ride.pickupLat, ride.pickupLng),
        to: point,
        maxMeters: max,
      ) !=
      null) {
    return null;
  }
  try {
    await PickupMoveController(
      api: AppScope.instance.api,
      session: AppScope.instance.ride,
      airportAt: AppScope.instance.airports.at,
    ).move(tripId: id, address: selection.pickup, to: point);
  } on PickupMoveException catch (error) {
    // Reviewer R4: each pickup-move answer keeps its own meaning; too far
    // (the server measured from the booked pickup) is priced instead.
    final failure = switch (error.failure) {
      PickupMoveFailure.tooFar => null,
      PickupMoveFailure.fixedAfterArrival => RouteChangeFailure.pickupLocked,
      PickupMoveFailure.stale => RouteChangeFailure.stale,
      PickupMoveFailure.rideFinished => RouteChangeFailure.rideFinished,
      PickupMoveFailure.network => RouteChangeFailure.network,
      PickupMoveFailure.airportPoint => RouteChangeFailure.airportPoint,
    };
    if (failure == null) return null;
    throw RouteChangeException(failure);
  }
  return RouteChangeController.adoptMovedPickup(ride, selection.pickup, point);
}

/// Owner 2026-11-23 (search screen, "Justera"): prices moving the pickup of
/// a ride still being searched to [point], with the same route change the
/// route screen uses. Null when route changes are off for the trip.
Future<RouteChangeQuote?> previewSearchingPickup({
  required RideSnapshot ride,
  required String address,
  required GeoPoint point,
}) async {
  final changes = await _controllerFor(ride);
  if (!changes.available) return null;
  return changes.preview(
    ride: ride,
    pickupAddress: address,
    pickupPoint: point,
    destinationAddress: ride.destinationAddress,
    destinationPoint: GeoPoint(ride.destinationLat, ride.destinationLng),
    stops: [for (final stop in ride.stops) stop.address],
    stopPoints: [
      for (final stop in ride.stops) GeoPoint(stop.latitude, stop.longitude),
    ],
  );
}

/// Owner 2026-11-23 ("Justera" edit mode while searching): moves the pickup
/// with the existing flow. A move within the zone's `maxPickupMoveMeters`
/// is the same-price pickup move (`PATCH { pickup }`); a bigger one uses
/// [quote] (the new price the card showed and the rider confirmed with
/// "Bekräfta nytt pris"). A lower price on a card trip still asks where the
/// refund goes. Returns the saved ride, or null when nothing changed.
Future<RideSnapshot?> applySearchingPickup(
  BuildContext context, {
  required RideSnapshot ride,
  required String address,
  required GeoPoint point,
  RouteChangeQuote? quote,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  lastRouteDifferenceKr = null;
  try {
    final selection = RoutePickerSelection(
      pickup: address,
      pickupPoint: point,
      destination: ride.destinationAddress,
      stops: [for (final stop in ride.stops) stop.address],
    );
    final moved = await _smallPickupMove(ride, selection);
    if (moved != null) {
      lastRouteDifferenceKr = 0;
      return moved;
    }
    final changes = await _controllerFor(ride);
    final priced =
        quote ??
        await previewSearchingPickup(
          ride: ride,
          address: address,
          point: point,
        );
    if (priced == null || !context.mounted) return null;
    RefundDestination? refundTo;
    if (priced.differenceKr < 0 && !isCashPayment(ride.paymentMethod)) {
      final decision = await RouteChangeSheet.confirm(
        context,
        quote: priced,
        paymentMethod: ride.paymentMethod,
        paymentMethodId: ride.paymentMethodId,
        whileSearching: true,
      );
      if (!decision.confirmed || !context.mounted) return null;
      refundTo = decision.refundTo;
    }
    if (changes.contractWire) {
      final updated = await _propose(changes, ride, priced, null);
      if (updated != null) lastRouteDifferenceKr = priced.differenceKr;
      return updated;
    }
    final updated = await changes.apply(
      ride: ride,
      quote: priced,
      refundTo: refundTo,
    );
    await _creditWallet(refundTo, priced, before: ride, after: updated);
    lastRefundDestination = refundTo;
    lastRouteDifferenceKr = priced.differenceKr;
    return updated;
  } on RouteChangeException catch (error) {
    sayRouteChangeProblem(messenger, error);
    return null;
  }
}

/// Says why a route change stopped; nothing when the rider closed the bank's
/// check (an empty message).
void sayRouteChangeProblem(
  ScaffoldMessengerState? messenger,
  RouteChangeException error,
) {
  if (error.message.isEmpty) return;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error.message)));
}

/// v0.18.9 (driver group 7): a controller with the trip zone's
/// `routeChange.on` and `booking.maxStops` (on and 3 when no config of the
/// trip's currency can be read; the server checks both again).
Future<RouteChangeController> _controllerFor(RideSnapshot ride) async {
  RiderAppConfig? config;
  try {
    config = await AppScope.instance.riderConfig.forTrip(
      currency: ride.currency,
      pickupLat: ride.pickupLat,
      pickupLng: ride.pickupLng,
    );
  } catch (_) {
    config = null;
  }
  return RouteChangeController(
    api: AppScope.instance.api,
    geocoding: AppScope.instance.geocoding,
    session: AppScope.instance.ride,
    zoneAllows: config?.routeChangeOn ?? true,
    maxStops: config?.maxStops,
  );
}

/// Sends a confirmed change to the driver. Returns the saved ride when it
/// applied at once (the zone lets no driver refuse); null while the driver
/// is asked ([onProposed] is told, the trip screen waits for the answer).
Future<RideSnapshot?> _propose(
  RouteChangeController changes,
  RideSnapshot ride,
  RouteChangeQuote quote,
  void Function(TripRouteChange change)? onProposed,
) async {
  final change = await changes.propose(ride: ride, quote: quote);
  if (change != null && change.accepted) {
    return RouteChangeController.adoptAccepted(ride, change);
  }
  if (change != null) onProposed?.call(change);
  return null;
}

/// Q40: how far the pickup of [ride] may move after accept, from its
/// zone's config; the contract default when no config of the trip's
/// currency can be read.
Future<int> _maxPickupMoveMeters(RideSnapshot ride) async {
  try {
    final config = await AppScope.instance.riderConfig.forTrip(
      currency: ride.currency,
      pickupLat: ride.pickupLat,
      pickupLng: ride.pickupLng,
    );
    if (config != null) return config.maxPickupMoveMeters;
  } catch (_) {
    // The default below.
  }
  return RiderAppConfig.defaultMaxPickupMoveAfterAcceptMeters;
}

/// Where the last confirmed refund went, for the confirmation banner.
RefundDestination? lastRefundDestination;

/// rider-u36: the difference the server priced for the last confirmed
/// change (whole units), for the confirmation banner. The device's own
/// price can lag the server's, so `updated.price - ride.price` is only a
/// fallback.
double? lastRouteDifferenceKr;

/// A refund the rider sent to the Movera Wallet is credited right away.
///
/// rider-u42: the wallet part of a trip is only debited at completion, from
/// the saved (already lower) fare, so that part of the cut must not also be
/// credited now. Only what another method no longer pays is credited.
Future<void> _creditWallet(
  RefundDestination? refundTo,
  RouteChangeQuote quote, {
  required RideSnapshot before,
  required RideSnapshot after,
}) async {
  if (refundTo != RefundDestination.wallet || quote.differenceKr >= 0) return;
  try {
    final creditMinor = routeChangeWalletCreditMinor(
      quote: quote,
      before: before,
      after: after,
    );
    if (creditMinor <= 0) return;
    // Q8: the refund goes to the wallet balance of the trip's currency.
    final wallet = AppScope.instance.walletController.forCurrency(
      quote.currency,
    );
    final previous = await wallet.loadBalance();
    await wallet.refund(
      previous: previous,
      amount: Money(creditMinor, quote.currency).major,
    );
  } catch (_) {
    // The mock backend already holds the refund; the local ledger is a
    // convenience and must not block the route change.
  }
}

/// rider-u42: how much of a cheaper route change ([before] -> [after]) is
/// credited to the wallet now, in minor units of the quote's currency.
///
/// The completion charge (`WalletController.chargeCompletedRide`) debits a
/// wallet ride for its saved fare, and a "wallet first" ride for
/// min(wallet part, fare). Whatever that debit is now smaller by is already
/// the refund, so it is taken off the credit; only the rest (the part the
/// card no longer pays) is credited.
@visibleForTesting
int routeChangeWalletCreditMinor({
  required RouteChangeQuote quote,
  required RideSnapshot before,
  required RideSnapshot after,
}) {
  final refundMinor =
      -(quote.differenceMinor ??
          Money.fromLegacyMajor(
            quote.differenceKr,
            quote.currency,
          ).amountMinor);
  if (refundMinor <= 0) return 0;
  int walletPart(RideSnapshot ride) {
    final methodId = ride.paymentMethodId;
    final paidByWallet = methodId != null
        ? methodId == 'wallet'
        : WalletController.isWalletPayment(ride.paymentMethod);
    final fare = ride.fare.amountMinor;
    if (paidByWallet) return fare;
    final wallet = ride.walletAmountMinor;
    if (wallet <= 0) return 0;
    return wallet < fare ? wallet : fare;
  }

  final alreadyLess = walletPart(before) - walletPart(after);
  final credit = refundMinor - (alreadyLess > 0 ? alreadyLess : 0);
  return credit > 0 ? credit : 0;
}

/// The short confirmation shown after a route change went through.
void showRouteUpdated(
  BuildContext context, {
  required bool driverAssigned,
  String paymentMethod = '',
  double differenceKr = 0,
  String currency = Money.defaultCurrency,
  RefundDestination? refundTo,
  double? newPrice,
}) {
  final parts = <String>[
    driverAssigned
        ? context.l10n.routeUpdatedDriverTold
        : context.l10n.routeUpdated,
  ];
  // v0.18.143 (approved mockup screen 5a): while searching, pay in car,
  // the new price follows "Route updated" (the amount only, no new words).
  if (!driverAssigned && newPrice != null && isCashPayment(paymentMethod)) {
    parts.add(formatMajor(newPrice, currency));
  }
  // rider-u43: any change in minor units is told, not only half a unit.
  if (!isCashPayment(paymentMethod) &&
      Money.fromLegacyMajor(differenceKr, currency).amountMinor != 0) {
    // [differenceKr] is in whole units of [currency].
    final kr = formatMajor(differenceKr.abs(), currency);
    // rider-u231: the method's name in the app language.
    final method = paymentLabelFor(paymentMethod);
    if (differenceKr > 0) {
      parts.add(context.l10n.chargedTo(kr, method));
    } else if ((refundTo ?? lastRefundDestination) ==
        RefundDestination.wallet) {
      parts.add(context.l10n.creditedToWallet(kr));
    } else {
      parts.add(context.l10n.refundedToDays(kr, method));
    }
  }
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('route-updated-snack'),
        content: Text(parts.join(' · ')),
        duration: const Duration(seconds: 4),
      ),
    );
}

/// Removes one stop: prices the shorter route, confirms, applies.
Future<RideSnapshot?> removeRouteStop(
  BuildContext context, {
  required RideSnapshot ride,
  required int index,
  RouteChangeController? controller,
  void Function(TripRouteChange change)? onProposed,
}) async {
  if (index < 0 || index >= ride.stops.length) return null;
  lastRouteDifferenceKr = null;
  final changes = controller ?? await _controllerFor(ride);
  if (!context.mounted) return null;
  final kept = [
    for (var i = 0; i < ride.stops.length; i++)
      if (i != index) ride.stops[i],
  ];
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final quote = await changes.preview(
      ride: ride,
      destinationAddress: ride.destinationAddress,
      stops: [for (final stop in kept) stop.address],
      stopPoints: [
        for (final stop in kept) GeoPoint(stop.latitude, stop.longitude),
      ],
    );
    if (!context.mounted) return null;
    final decision = await RouteChangeSheet.confirm(
      context,
      quote: quote,
      paymentMethod: ride.paymentMethod,
      paymentMethodId: ride.paymentMethodId,
    );
    if (!decision.confirmed || !context.mounted) return null;
    if (changes.contractWire) {
      final updated = await _propose(changes, ride, quote, onProposed);
      if (updated != null) lastRouteDifferenceKr = quote.differenceKr;
      return updated;
    }
    final updated = await changes.apply(
      ride: ride,
      quote: quote,
      refundTo: decision.refundTo,
    );
    await _creditWallet(decision.refundTo, quote, before: ride, after: updated);
    lastRefundDestination = decision.refundTo;
    lastRouteDifferenceKr = quote.differenceKr;
    return updated;
  } on RouteChangeException catch (error) {
    sayRouteChangeProblem(messenger, error);
    return null;
  }
}

/// Markers for the stops between pickup and destination.
Set<Marker> routeStopMarkers(List<RouteStop> stops) => {
  for (var i = 0; i < stops.length; i++)
    Marker(
      markerId: MarkerId('stop-$i'),
      position: LatLng(stops[i].latitude, stops[i].longitude),
      infoWindow: InfoWindow(
        title: L10n.current.stopNumber('${i + 1}'),
        snippet: stops[i].address,
      ),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
    ),
};

/// Pickup → stops → destination as one straight-line route.
List<LatLng> routeWithStops({
  required LatLng pickup,
  required List<RouteStop> stops,
  required LatLng destination,
}) => [
  pickup,
  for (final stop in stops) LatLng(stop.latitude, stop.longitude),
  destination,
];
