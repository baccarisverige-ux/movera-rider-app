import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart'
    show RideSnapshot;
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_ride_realtime.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/scheduled_ride_rules.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_cancel_asked.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

abstract final class ReservationLiveRide {
  static const _fallback = LatLng(59.3293, 18.0686);

  static MatchedDriver driverOf(ReservationDriver driver) {
    final parts = (driver.vehicle ?? '')
        .split(' ')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    return MatchedDriver(
      id: 'rsv-driver-${driver.firstName}',
      firstName: driver.firstName,
      rating: driver.rating,
      vehicleMake: parts.isNotEmpty ? parts.first : driver.vehicle,
      vehicleModel: parts.length > 1 ? parts.sublist(1).join(' ') : null,
      plate: driver.plate,
      photoAsset: driver.photoAsset,
    );
  }

  /// rider-u166: makes [ride] the ride the completion screen describes, so
  /// it shows this reservation's driver, receipt and tip currency rather
  /// than the previous Book Now ride's.
  static void rememberCompleted(Reservation ride) =>
      ReservationController.rememberCompleted(
        ride,
        driver: ride.driver == null ? null : driverOf(ride.driver!),
        notes: notesOf(ride),
      );

  static RideNotes notesOf(Reservation ride) => RideNotes.fromNote(ride.note);

  static LatLng _point(ReservationPlace place) {
    if (place.lat != null && place.lng != null) {
      return LatLng(place.lat!, place.lng!);
    }
    return _fallback;
  }

  static ReservationController _controller(ReservationController? controller) =>
      controller ?? AppScope.instance.reservations;

  static WaitingForDriver pageFor(
    Reservation ride, {
    ReservationController? controller,
    CardRenewalConfirm? cardConfirm,
    Future<bool?> Function()? payInCarOffered,
    Future<void> Function(BuildContext, RidePaymentMethod)? changeRidePayment,
  }) {
    final reservations = _controller(controller);
    final realtime = ReservationRideRealtime(
      controller: reservations,
      reservationId: ride.reservationId,
    );
    // rider-u53: the terms the rider confirmed against, so the fee they saw
    // is the fee recorded (as the Upcoming screen does).
    ReservationCancelTerms? shownTerms;
    ReservationCancelTerms termsNow() => reservations.cancelTermsFor(
      reservations.byId(ride.reservationId) ?? ride,
    );

    final pickup = _point(ride.pickup);
    final drop = _point(ride.destination);
    // T20 (3): the one road to the ride page, with the booked ride's own
    // feed and hooks.
    return RidePageRoad.booked(
      RideSnapshot(
        // The page takes its stage from the feed, not from here.
        status: RideStatus.driverAssigned,
        savedAt: DateTime.now(),
        pickupAddress: ride.pickup.label,
        destinationAddress: ride.destination.label,
        pickupLat: pickup.latitude,
        pickupLng: pickup.longitude,
        destinationLat: drop.latitude,
        destinationLng: drop.longitude,
        // rider-r4-28: the booked stops reach the live ride.
        stops: [
          for (final stop in ride.stops)
            if (stop.lat != null && stop.lng != null)
              RouteStop(
                address: stop.label,
                latitude: stop.lat!,
                longitude: stop.lng!,
              ),
        ],
        rideType: ride.categoryName,
        price: ride.price,
        moveraDiscountMinor: ride.moveraDiscountMinor,
        cardOffMinor: ride.cardOffMinor,
        currency: ride.currency,
        paymentMethod: ride.paymentMethod,
        notes: notesOf(ride),
        driver: ride.driver == null ? null : driverOf(ride.driver!),
        rideId: ride.reservationId,
      ),
      realtime: realtime,
      hooks: BookedRideHooks(
        // Row L-LIVE-CARD-RENEWAL-NOTE: the booked ride's card note goes live.
        cardRenewal: ride.cardRenewal,
        // The booked ride as the controller has it now (its note may go).
        cardRenewalNow: () =>
            reservations.byId(ride.reservationId)?.cardRenewal,
        paymentBrand: ride.paymentBrand,
        cardRenewalChanges: reservations,
        changeRidePaymentFor: changeRidePayment,
        // The ride's pickup zone, read once: no pay in the car there = the
        // refused note keeps only its deadline (L 09:23).
        payInCarOffered:
            payInCarOffered ??
            () async => payInCarOfferedIn(
              await AppScope.instance.riderConfig.forPickup(
                ride.pickup.lat,
                ride.pickup.lng,
              ),
            ),
        cardConfirm: cardConfirm,
        timeZone: ride.timeZone,
        // rider-u44: the reservation's own category for its waiting terms,
        // never the Book Now session's last booked one.
        categoryId: ride.categoryId,
        cancelFeeNote: () async {
          final terms = termsNow();
          shownTerms = terms;
          return ReservationFormat.cancelTermsTitle(terms);
        },
        onCancel: (context, reasonId) async {
          // No terms shown: the page's own line said "no fee".
          final terms = shownTerms ?? termsNow().asFree();
          shownTerms = null;
          await cancelReservationAsShown(
            context,
            reservations,
            reservations.byId(ride.reservationId) ?? ride,
            shown: terms,
            reasonId: reasonId ?? 'rider_cancelled_live',
          );
          if (!context.mounted) return;
          Navigator.of(context).popUntil(AppRoutes.isHomeRoute);
        },
        onDriverCancelled: (context) async {
          if (!context.mounted) return;
          // The parent is either Upcoming Reservation or Home. Returning one
          // route preserves the reverse path and leaves the reservation alive.
          Navigator.of(context).pop();
        },
        onTerminal: (context, status) async {
          if (!context.mounted) return;
          Navigator.of(context).popUntil(AppRoutes.isHomeRoute);
        },
        onCompleted: (context, status) async {
          if (!context.mounted) return;
          rememberCompleted(reservations.byId(ride.reservationId) ?? ride);
          final completionRealtime = ReservationRideRealtime(
            controller: reservations,
            reservationId: ride.reservationId,
          );
          Navigator.of(context).pushReplacement(
            RideStageTransition(
              RideCompleted(
                status: status,
                rideId: ride.reservationId,
                realtime: completionRealtime,
                persistOnDemandState: false,
                feedbackAvailableOnCompletion: true,
                showConnectionBanner: false,
                onClose: (completionContext) async {
                  if (!completionContext.mounted) return;
                  Navigator.of(
                    completionContext,
                  ).popUntil(AppRoutes.isHomeRoute);
                },
              ),
              settings: const RouteSettings(name: AppRoutes.rideCompleted),
            ),
          );
        },
      ),
    );
  }

  static Future<void> open(
    BuildContext context,
    Reservation ride, {
    ReservationController? controller,
    bool replace = false,
  }) {
    final route = BottomToTopTransition(
      pageFor(ride, controller: controller),
      settings: const RouteSettings(name: AppRoutes.reservationLive),
    );
    if (replace) {
      return Navigator.of(context).pushReplacement(route);
    }
    return Navigator.of(context).push(route);
  }
}
