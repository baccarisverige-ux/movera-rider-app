import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart'
    show RideSnapshot;
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// T20 (3) (owner 27 Dec; Rules plan/reports/OLD-DESIGN-PROOF-FABLE-
/// 2026-12-27.md, job R-1): the ONE place that builds the ride page.
///
/// The live road (the driver accepted on the searching screen) and the
/// reopen road (the app opened again on a saved ride) give it the same
/// thing, a [RideSnapshot], and nothing of their own: the page reads its
/// live feed (AppScope.instance.rideRealtime), its code and its driver
/// updates itself. A ride booked ahead comes in the same way, plus its own
/// feed (the reservation's) and [BookedRideHooks].
///
/// test/ride_page_guard/one_road_test.dart fails when any other file in
/// lib/ builds the page.
abstract final class RidePageRoad {
  /// The live road and the reopen road. [realtime]: only the feed a test
  /// hands the searching screen; null in the app, where the page reads
  /// AppScope.instance.rideRealtime.
  static WaitingForDriver of(RideSnapshot ride, {RideRealtime? realtime}) =>
      _page(ride, realtime: realtime);

  /// A ride booked ahead, live: its own feed and what only it has.
  static WaitingForDriver booked(
    RideSnapshot ride, {
    required RideRealtime realtime,
    required BookedRideHooks hooks,
  }) => _page(ride, realtime: realtime, booked: hooks);

  /// The saved ride for the live road, at the moment of the accept.
  static RideSnapshot accepted({
    required String pickupAddress,
    required String destinationAddress,
    required LatLng pickupPosition,
    required LatLng destinationPosition,
    required String rideType,
    required double price,
    required int moveraDiscountMinor,
    required String currency,
    required String paymentMethod,
    required int walletAmountMinor,
    required RideNotes notes,
    required List<RouteStop> stops,
    required MatchedDriver? driver,
  }) => RideSnapshot(
    status: RideStatus.driverAssigned,
    savedAt: DateTime.now(),
    pickupAddress: pickupAddress,
    destinationAddress: destinationAddress,
    pickupLat: pickupPosition.latitude,
    pickupLng: pickupPosition.longitude,
    destinationLat: destinationPosition.latitude,
    destinationLng: destinationPosition.longitude,
    rideType: rideType,
    price: price,
    paymentMethod: paymentMethod,
    moveraDiscountMinor: moveraDiscountMinor,
    currency: currency,
    walletAmountMinor: walletAmountMinor,
    notes: notes,
    stops: stops,
    driver: driver,
  );

  static WaitingForDriver _page(
    RideSnapshot ride, {
    RideRealtime? realtime,
    BookedRideHooks? booked,
  }) => WaitingForDriver(
    pickupAddress: ride.pickupAddress,
    destinationAddress: ride.destinationAddress,
    pickupPosition: LatLng(ride.pickupLat, ride.pickupLng),
    destinationPosition: LatLng(ride.destinationLat, ride.destinationLng),
    rideType: ride.rideType,
    price: ride.price,
    cardOffMinor: ride.cardOffMinor,
    moveraDiscountMinor: ride.moveraDiscountMinor,
    currency: ride.currency,
    paymentMethod: ride.paymentMethod,
    walletAmountMinor: ride.walletAmountMinor,
    notes: ride.notes,
    stops: ride.stops,
    driver: ride.driver,
    realtime: realtime,
    // Only a booked ride names its own id: the live and the reopened ride
    // are the session's ride.
    rideId: booked == null ? null : ride.rideId,
    categoryId: booked?.categoryId,
    persistRideSnapshot: booked == null,
    // rider-u55: reservations are device-local; no server route quote.
    routeChangeSupported: booked == null,
    cardRenewal: booked?.cardRenewal,
    cardRenewalNow: booked?.cardRenewalNow,
    paymentBrand: booked?.paymentBrand,
    cardRenewalChanges: booked?.cardRenewalChanges,
    changeRidePaymentFor: booked?.changeRidePaymentFor,
    payInCarOffered: booked?.payInCarOffered,
    cardConfirm: booked?.cardConfirm,
    timeZone: booked?.timeZone,
    cancelFeeNote: booked?.cancelFeeNote,
    onCancel: booked?.onCancel,
    onDriverCancelled: booked?.onDriverCancelled,
    onTerminal: booked?.onTerminal,
    onCompleted: booked?.onCompleted,
  );
}

/// What only a ride booked ahead gives its live page
/// (reservation_live_ride.dart).
class BookedRideHooks {
  const BookedRideHooks({
    this.categoryId,
    this.cardRenewal,
    this.cardRenewalNow,
    this.paymentBrand,
    this.cardRenewalChanges,
    this.changeRidePaymentFor,
    this.payInCarOffered,
    this.cardConfirm,
    this.timeZone,
    this.cancelFeeNote,
    this.onCancel,
    this.onDriverCancelled,
    this.onTerminal,
    this.onCompleted,
  });

  final String? categoryId;
  final CardRenewal? cardRenewal;
  final CardRenewal? Function()? cardRenewalNow;
  final String? paymentBrand;
  final Listenable? cardRenewalChanges;
  final Future<void> Function(BuildContext, RidePaymentMethod)?
  changeRidePaymentFor;
  final Future<bool?> Function()? payInCarOffered;
  final CardRenewalConfirm? cardConfirm;
  final String? timeZone;
  final Future<String?> Function()? cancelFeeNote;
  final Future<void> Function(BuildContext context, String? reasonId)? onCancel;
  final Future<void> Function(BuildContext context)? onDriverCancelled;
  final Future<void> Function(BuildContext context, RideStatus status)?
  onTerminal;
  final Future<void> Function(BuildContext context, RideStatus status)?
  onCompleted;
}
