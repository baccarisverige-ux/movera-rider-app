import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_booked_popup.dart';
import 'package:movera_rider/features/reservations/presentation/review_changes.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/application/scheduled_ride_booking.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Create or update after pickup is already confirmed. Never Finding Driver.
class ScheduledRideCheckout {
  static ReservationDraft draftFrom({
    required RideSelectionController selection,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    String? note,
    String? parentReservationId,
    double? price,
    String? timeZone,
    List<ReservationPlace> stops = const <ReservationPlace>[],
  }) {
    final picked = selection.scheduledFor;
    if (picked == null) {
      throw StateError('scheduled checkout needs a pickup time');
    }
    // rider-63: as ScheduledRideBooking.confirm books it.
    final zone = ScheduledRideBooking.pickupTimeZone(
      pickup,
      timeZone: timeZone,
    );
    final when = ScheduledRideBooking.pickupInstant(picked, zone);
    final ride = selection.rideById(selection.selectedRideId);
    final payment = selection.selectedPaymentItem();
    if (payment == null) {
      throw StateError('scheduled checkout needs an available payment method');
    }
    return ReservationDraft(
      scheduledPickupAt: when,
      // route-eta-2026-12-01 (owner): the drop-off is the pickup time plus
      // the quote's trip time (was: plus the pickup "N min" constant).
      // Review round 3: only from the server quote's trip time; none = no
      // drop-off time (never the pickup "N min" constant).
      estimatedDropoffAt:
          switch (selection.authoritativeQuotes[ride.id]?.tripMinutes) {
            final int m => when.add(Duration(minutes: m)),
            _ => null,
          },
      pickup: pickup,
      destination: destination,
      categoryId: ride.id,
      categoryName: ride.name,
      categoryImage: ride.image,
      passengerCount: ride.seats,
      price: price ?? ScheduledRideBooking.quotedPrice(selection, ride.id),
      // PROMOTIONS price (0.18.213): the quote's applied discount.
      moveraDiscountMinor:
          selection.authoritativeQuotes[ride.id]?.appliedOffMinor ?? 0,
      currency: selection.currency,
      paymentMethod: payment.name,
      paymentBrand: payment.brand,
      note: note,
      parentReservationId: parentReservationId,
      timeZone: zone,
      stops: stops,
      // v0.18.205 guest booking: this booking's guest only.
      guestName: GuestRiderDraft.instance.nameToSend,
    );
  }

  static Future<Reservation?> run(
    BuildContext context, {
    required ReservationController reservations,
    required RideSelectionController selection,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    required LatLng pickupPosition,
    String? note,
    String? parentReservationId,
    String? editingReservationId,
    Reservation? original,
    String? timeZone,
    List<ReservationPlace> stops = const <ReservationPlace>[],
    Future<double?> Function(double reviewedPrice)? requote,
    // v0.18.174: the rider already said yes to a higher price.
    bool priceAccepted = false,
    // The bank-checked PaymentIntent of the repeat, the wallet sheet's
    // payment method and the hold the rider saw (as a ride now).
    String? cardCheck,
    String? walletMethodId,
    Money? cardHoldShown,
    // v0.18.247 bookLater.sameBooked: one more car on purpose.
    bool anotherCar = false,
    // Before the "You're booked" box: closes Set pickup when it stayed.
    Future<void> Function()? onBooked,
  }) async {
    if (selection.entersFindingDriver || !selection.createsReservation) {
      throw StateError('scheduled checkout cannot enter Finding Driver');
    }
    if (selection.scheduledFor == null) return null;

    final confirmedPickup = ReservationPlace(
      label: pickup.label,
      lat: pickup.lat ?? pickupPosition.latitude,
      lng: pickup.lng ?? pickupPosition.longitude,
      subtitle: pickup.subtitle,
    );
    final draft = draftFrom(
      selection: selection,
      pickup: confirmedPickup,
      destination: destination,
      note: note,
      parentReservationId: parentReservationId,
      timeZone: timeZone,
      stops: stops,
    );

    if (editingReservationId != null && original != null) {
      final accepted = await Navigator.of(context).push<bool>(
        BottomToTopTransition(
          ReviewChangesPage(
            original: original,
            draft: draft,
            controller: reservations,
          ),
        ),
      );
      if (accepted != true || !context.mounted) return null;
      // rider-r4-35: Review changes has no time limit; a quote that ran out
      // meanwhile is priced again ([requote] agrees a new price with the
      // rider, null: nothing is saved) instead of refusing the edit.
      var price = draft.price;
      final ride = selection.selectedRideId;
      if (requote != null && selection.authoritativePriceFor(ride) == null) {
        // PROMOTIONS price (0.18.213): the price reviewed and the new one
        // are compared as what the rider pays (a discount that is gone is
        // a rise).
        final next = await requote(draft.payPrice);
        if (next == null || !context.mounted) return null;
        final fresh = selection.authoritativeQuotes[ride];
        final payNext = fresh == null
            ? next
            : Money(fresh.payMinor, fresh.currency).major;
        // v0.18.174: only a rise is asked, so a higher price was accepted.
        if (payNext > draft.payPrice) priceAccepted = true;
        price = next;
      }
      return ScheduledRideBooking.confirm(
        reservations: reservations,
        selection: selection,
        pickup: confirmedPickup,
        destination: destination,
        note: note,
        editingReservationId: editingReservationId,
        price: price,
        timeZone: timeZone,
        stops: stops,
        priceAccepted: priceAccepted,
      );
    }

    final created = await ScheduledRideBooking.confirm(
      reservations: reservations,
      selection: selection,
      pickup: confirmedPickup,
      destination: destination,
      note: note,
      parentReservationId: parentReservationId,
      price: draft.price,
      timeZone: timeZone,
      stops: stops,
      priceAccepted: priceAccepted,
      cardCheck: cardCheck,
      walletMethodId: walletMethodId,
      cardHoldShown: cardHoldShown,
      anotherCar: anotherCar,
    );
    await onBooked?.call();
    if (context.mounted) {
      await showReservationBookedPopup(context);
    }
    return created;
  }
}
