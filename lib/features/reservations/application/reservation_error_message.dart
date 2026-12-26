import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/wallet/domain/rider_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What the rider was doing to a scheduled ride when it failed.
enum ReservationAction { book, edit, cancel }

/// A specific, honest message for a failed scheduled-ride action, always
/// saying what state the ride is left in.
///
/// These failures used to be silent: the button stopped spinning and nothing
/// told the rider whether the ride was booked, changed or still on.
String reservationErrorMessage(
  Object error,
  ReservationAction action, {
  String? paidWith,
}) {
  if (error is ScheduledQuoteRequiredException) {
    return action == ReservationAction.edit
        ? L10n.current.resErrNoPriceEdit
        : L10n.current.resErrNoPriceBook;
  }
  // Contract v0.18.17: the zone's Book later rules, in plain words.
  if (error is BookLaterRefusedException) {
    final l = L10n.current;
    return switch (error.reason) {
      'booking_too_soon' => l.resErrTooSoon(error.limit ?? 15),
      // v0.18.227: the server's number, else the contract default 6.
      'booking_too_far' => l.resErrTooFar(error.limit ?? 6),
      'trip_too_long' => l.resErrTripTooLong,
      'reservations_off' => l.resErrZoneOff,
      // B1.34 (v0.18.81): default 3 = contract configDefaults.reservations.
      'booked_rides_limit' => l.resErrBookedRidesLimit(error.limit ?? 3),
      _ => l.resErrChangeTooLate(error.limit ?? 60),
    };
  }
  if (error is ReservationsUnavailableException) {
    return L10n.current.resErrUnavailable;
  }
  if (error is EarlierRideUnconfirmedException) {
    return L10n.current.resErrBookServer;
  }
  // J10 (contract v0.18.84 `debtModel.maxRiderDebt`): a booked ride paid
  // in the car while the rider owes at or above the max; nothing booked.
  if (RiderDebtRefusal.messageOf(error) case final text?) return text;
  // A paused or blocked account cannot book: the words of a ride now.
  if (action == ReservationAction.book &&
      error is ApiError &&
      error.detail == 'account_suspended') {
    return L10n.current.accountSuspended;
  }
  // New terms to accept first: the words of a ride now, never "check the
  // time"; the terms page opens beside them.
  if (action == ReservationAction.book &&
      error is ApiError &&
      error.detail == 'terms_not_accepted') {
    return L10n.current.bookingFailed;
  }
  // L-RESCHEDULE-402-WORDS: a change of a booked card ride refused with
  // HTTP 402 names the card; nothing changed and no money moved.
  if (action == ReservationAction.edit &&
      error is ApiError &&
      error.statusCode == 402) {
    switch (error.detail) {
      case 'payment_action_required':
        return L10n.current.resErrEditCardCheck;
      case 'payment_declined':
        return L10n.current.resErrEditCardDeclined;
      // L-402-WALLET-WORDS (contract 0.18.245 errorTexts): an Apple Pay /
      // Google Pay ride without a saved agreement cannot take a higher
      // price; the rider chooses another method first.
      case 'wallet_no_higher_price':
        return L10n.current.walletNoHigherPrice(walletNameOf(paidWith));
    }
  }
  final kind = riderErrorKind(error);
  final l = L10n.current;
  return switch (action) {
    ReservationAction.cancel => switch (kind) {
      RiderErrorKind.offline => l.resErrCancelOffline,
      RiderErrorKind.rateLimited => l.resErrCancelRate(_tryAgain(error)),
      RiderErrorKind.serverTrouble => l.resErrCancelServer,
      RiderErrorKind.refused => l.resErrCancelRefused,
      RiderErrorKind.unknown => l.resErrCancelUnknown,
    },
    ReservationAction.book => switch (kind) {
      RiderErrorKind.offline => l.resErrBookOffline,
      RiderErrorKind.rateLimited => l.resErrBookRate(
        _capitalised(_tryAgain(error)),
      ),
      RiderErrorKind.serverTrouble => l.resErrBookServer,
      RiderErrorKind.refused => l.resErrBookRefused,
      RiderErrorKind.unknown => l.resErrBookUnknown,
    },
    ReservationAction.edit => switch (kind) {
      RiderErrorKind.offline => l.resErrEditOffline,
      RiderErrorKind.rateLimited => l.resErrEditRate(
        _capitalised(_tryAgain(error)),
      ),
      RiderErrorKind.serverTrouble => l.resErrEditServer,
      RiderErrorKind.refused => l.resErrEditRefused,
      RiderErrorKind.unknown => l.resErrEditUnknown,
    },
  };
}

String _tryAgain(Object error) {
  final wait = riderRetryWait(error);
  return wait == null
      ? L10n.current.retryInAMoment
      : L10n.current.retryIn(wait);
}

String _capitalised(String text) => text[0].toUpperCase() + text.substring(1);
