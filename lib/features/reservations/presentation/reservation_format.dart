import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/core/contracts/cancel_fee.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/domain/scheduled_ride_rules.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/formatters/place_format.dart';
import 'package:movera_rider/l10n/l10n.dart';

abstract final class ReservationFormat {
  /// What the rider pays: the server's final amount when known (an
  /// ended-early trip), else the booked price.
  static String price(Reservation ride) {
    final charged = ride.chargedFare;
    if (charged != null) return formatMoney(charged);
    // PROMOTIONS price (0.18.213): before boarding, the fare less the
    // booked trip's Movera discount. From boarding on and in History the
    // price is as before (the pay-in-car line and the receipt are Movera
    // credit batch 1's), but a card ride: the card pays the lower price.
    final beforeBoarding =
        ride.status.isUpcoming && ride.status != ReservationStatus.inProgress;
    return formatMajor(
      beforeBoarding
          ? ride.payPrice
          : TripDiscount.payMajor(ride.price, ride.cardOffMinor, ride.currency),
      ride.currency,
    );
  }

  /// UI-06: the chip on a finished ride in History. Driver-dispatch badges
  /// ("Driver pending" / "Driver assigned") mean nothing once a ride is over.
  static String? historyStatus(Reservation ride) {
    switch (ride.status) {
      case ReservationStatus.completed:
        if (ride.paymentFailed) return L10n.current.resPaymentFailed;
        // Deep-fix H-4: a paid early end is listed as completed, labelled
        // "Ended early".
        if (ride.endedEarly) return L10n.current.endedEarly;
        // v0.10.4: the contract word (statusWords tripStatus.completed).
        return statusWord(L10n.current, 'tripStatus', 'completed');
      case ReservationStatus.cancelled:
        if (ride.endedEarly) return L10n.current.endedEarly;
        final fee = ride.cancellationFee;
        if (fee != null && fee.isPositive) {
          return L10n.current.resCancelledFee(money(fee));
        }
        return L10n.current.resCancelled;
      default:
        return null;
    }
  }

  static Map<String, String> get _reasonLabels => <String, String>{
    'rider_no_show': L10n.current.reasonNoShow,
    'system_no_driver': L10n.current.termNoDriverFound,
    'system_payment_failed': L10n.current.reasonPayment,
    'system_zone_closed': L10n.current.reasonZoneClosed,
    'system_error': L10n.current.reasonError,
    // rider-u112: the codes History writes for a ride the server ended,
    // and the English labels older builds stored for the same causes.
    'system_expired': L10n.current.reasonRequestExpired,
    'system_cancelled': L10n.current.reasonCancelledBySystem,
    'system_trip_failed': L10n.current.reasonRideFailed,
    'driver_ended': L10n.current.reasonDriverEnded,
    // 0.18.246 limitedSession.bookedRide.cancelledByBlock: the booked ride of
    // a rider still blocked at its search time, cancelled by Movera.
    'system_rider_blocked': L10n.current.cancelledByMovera,
    // rider-j8-3: the codes reservations record themselves
    // (ReservationController.noDriverFoundReason, the live-ride cancel).
    'no_driver_found': L10n.current.termNoDriverFound,
    'rider_cancelled_live': L10n.current.reasonRiderCancelledLive,
    'No driver found': L10n.current.termNoDriverFound,
    'Request expired': L10n.current.reasonRequestExpired,
    'Cancelled by Movera': L10n.current.cancelledByMovera,
    'Cancelled by the system': L10n.current.reasonCancelledBySystem,
    'No-show': L10n.current.reasonNoShow,
    'Ride failed': L10n.current.reasonRideFailed,
    'Driver ended the ride': L10n.current.reasonDriverEnded,
  };

  /// UI-07: a cancel reason as riders read it. Reason codes
  /// (`plans_changed`) map to their labels; the English labels older
  /// records hold ("No driver found") are translated too, and any other
  /// label is shown as it is.
  static String reasonLabel(String raw) {
    final value = raw.trim();
    final known = knownReasonLabel(value);
    if (known != null) return known;
    if (RegExp(r'^[a-z0-9]+(_[a-z0-9]+)+$').hasMatch(value)) {
      final words = value.replaceAll('_', ' ');
      return '${words[0].toUpperCase()}${words.substring(1)}';
    }
    return value;
  }

  /// P1b: the translated label of a known reason code (or an old English
  /// label); null for anything else, so a screen never shows raw text.
  static String? knownReasonLabel(String raw) {
    final value = raw.trim();
    for (final phase in CancelPhase.values) {
      for (final reason in CancellationReason.forPhase(phase)) {
        if (reason.id == value) return reason.label;
      }
    }
    final known = _reasonLabels[value];
    if (known != null) return known;
    if (value.startsWith('admin_')) return L10n.current.cancelledByMovera;
    return null;
  }

  /// "5 Jan", "5 janv.", "5 jan.": intl's month names in the app language.
  static String _dayMonth(DateTime when) => L10n.formatDate(when, 'd MMM');

  static String time(DateTime when) {
    final hour = when.hour.toString().padLeft(2, '0');
    final minute = when.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String weekdayDate(DateTime when) {
    return L10n.formatDate(when, 'EEE, d MMM');
  }

  static String longDate(DateTime when) {
    return L10n.formatDate(when, 'EEE, d MMM y');
  }

  static String reservedHeadline(DateTime when) {
    return L10n.current.resReservedFor(weekdayDate(when), time(when));
  }

  /// rider-j8-2: a completed or cancelled reservation is no longer
  /// "reserved for" anything.
  static String pastHeadline(DateTime when) {
    return L10n.current.resWasScheduledFor(weekdayDate(when), time(when));
  }

  static String scheduledReady(DateTime when) {
    return L10n.current.resKeepReady(weekdayDate(when), time(when));
  }

  static String get notifyWhenAssigned => L10n.current.resNotifyAssigned;

  /// [amount] whole units of [currency] (kronor unless the ride says).
  static String kr(double amount, [String currency = 'SEK']) =>
      formatMajor(amount, currency);

  static String remainingCompact(DateTime when, {DateTime? now}) {
    final left = when.difference(now ?? DateTime.now());
    if (left.inSeconds < 60) return L10n.current.now;
    final days = left.inDays;
    final hours = left.inHours % 24;
    final minutes = left.inMinutes % 60;
    if (days > 0) {
      return hours > 0
          ? L10n.current.durDaysHours('$days', '$hours')
          : L10n.current.durDays('$days');
    }
    if (hours > 0) {
      return minutes > 0
          ? L10n.current.durHoursMinutes('$hours', '$minutes')
          : L10n.current.durHours('$hours');
    }
    return L10n.current.durMinutes('$minutes');
  }

  static ({String primary, String? secondary}) remainingParts(
    DateTime when, {
    DateTime? now,
  }) {
    final left = when.difference(now ?? DateTime.now());
    if (left.inSeconds < 60) {
      return (primary: L10n.current.now, secondary: null);
    }
    final days = left.inDays;
    final hours = left.inHours % 24;
    final minutes = left.inMinutes % 60;
    if (days > 0) {
      return (
        primary: L10n.current.durDays('$days'),
        secondary: hours > 0 ? L10n.current.durHours('$hours') : null,
      );
    }
    if (hours > 0) {
      return (
        primary: L10n.current.durHours('$hours'),
        secondary: minutes > 0 ? L10n.current.durMinutes('$minutes') : null,
      );
    }
    return (primary: L10n.current.durMinutes('$minutes'), secondary: null);
  }

  static String shortPlace(String raw) => shortenPlace(raw);

  static String cardDate(DateTime when, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final today = DateTime(clock.year, clock.month, clock.day);
    final day = DateTime(when.year, when.month, when.day);
    if (day == today) return L10n.current.todayDate(_dayMonth(when));
    // rider-64: the next calendar day. today + 24 h is 01:00 of it on the
    // spring-forward day.
    if (day == DateTime(clock.year, clock.month, clock.day + 1)) {
      return L10n.current.tomorrowDate(_dayMonth(when));
    }
    return weekdayDate(when);
  }

  static String pickupAt(DateTime when) =>
      L10n.current.pickupAtTime(time(when));

  static String dropoffAt(DateTime when) =>
      L10n.current.dropoffAround(time(when));

  static String statusTitle(Reservation ride) {
    switch (ride.status) {
      case ReservationStatus.cancelled:
        return L10n.current.resStatusCancelled;
      case ReservationStatus.completed:
        return L10n.current.resStatusCompleted;
      // Owner D (v0.18.19): "Driver assigned" until the driver drives,
      // then "The driver is on the way".
      case ReservationStatus.driverAssigned:
        return L10n.current.driverAssigned;
      case ReservationStatus.driverEnRoute:
        return L10n.current.etaOnTheWay;
      case ReservationStatus.driverArrived:
        return L10n.current.etaDriverArrived;
      case ReservationStatus.inProgress:
        return L10n.current.etaRideInProgress;
      case ReservationStatus.scheduled:
      case ReservationStatus.driverAssignmentPending:
        return L10n.current.resStatusConfirmed;
    }
  }

  /// [showDriver] false (admin's showDriverOnAccept off, driver not yet on
  /// the way) keeps the driver's name out of the body (rider-u163).
  static String statusBody(
    Reservation ride, {
    required String assignmentDisclaimer,
    bool showDriver = true,
  }) {
    switch (ride.status) {
      case ReservationStatus.cancelled:
        return ride.cancellationReason == null ||
                ride.cancellationReason!.isEmpty
            ? L10n.current.resBodyCancelled
            : L10n.current.resBodyCancelledReason(
                reasonLabel(ride.cancellationReason!),
              );
      case ReservationStatus.completed:
        return L10n.current.resBodyCompleted;
      case ReservationStatus.driverAssigned:
      case ReservationStatus.driverEnRoute:
      case ReservationStatus.driverArrived:
      case ReservationStatus.inProgress:
        final driver = ride.driver;
        // Owner D: no driver details before driver_to_pickup.
        if (driver == null ||
            !showDriver ||
            ride.status == ReservationStatus.driverAssigned) {
          return L10n.current.resBodyDriverAssigned;
        }
        return L10n.current.resBodyNameAssigned(driver.firstName);
      case ReservationStatus.scheduled:
      case ReservationStatus.driverAssignmentPending:
        return assignmentDisclaimer;
    }
  }

  static String driverBadge(Reservation ride) {
    if (ride.driverAssigned) return L10n.current.driverAssigned;
    return L10n.current.driverPending;
  }

  static String historyWhen(Reservation ride, {DateTime? now}) {
    // Owner decision 9: "Today" is the pickup zone's today.
    final zoneNow = zoneWallTime(now ?? DateTime.now(), ride.timeZone);
    return '${cardDate(ride.pickupWallTime, now: zoneNow)} · '
        '${time(ride.pickupWallTime)}';
  }

  /// "50 kr", "5 €": the app's one money format (UI-10).
  static String money(Money amount) => formatMoney(amount);

  /// "1 h", "1 h 30 min", "45 min".
  static String window(Duration window) {
    final hours = window.inHours;
    final minutes = window.inMinutes % 60;
    if (hours == 0) return L10n.current.durMin('$minutes');
    if (minutes == 0) return L10n.current.durH('$hours');
    return L10n.current.durHMin('$hours', '$minutes');
  }

  /// "06:55" today, else "Mon, 23 Sep, 06:55".
  static String moment(DateTime when, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final sameDay =
        when.year == today.year &&
        when.month == today.month &&
        when.day == today.day;
    return sameDay ? time(when) : '${weekdayDate(when)}, ${time(when)}';
  }

  /// [terms]' free-cancel end on the pickup zone's clock (owner decision
  /// 9), with the day when it is not that zone's today.
  static String _freeUntil(ReservationCancelTerms terms) => moment(
    zoneWallTime(terms.freeUntil, terms.timeZone),
    now: zoneWallTime(terms.at, terms.timeZone),
  );

  /// A cancel amount on the cancel sheet and in "Things to know": whole
  /// amounts keep their decimals ("45,00 kr", "5.000 DT"; owner money rule,
  /// Rules decisions/session-2026-11-06.md:1275; BQ-M22 supervisor MF2).
  static String _fee(Money amount) => formatMoneyFull(amount);

  /// Cancel sheet headline for [terms].
  static String cancelTermsTitle(ReservationCancelTerms terms) {
    // Supervisor MF1: no server preview on a real build → no amount.
    if (!terms.known) return L10n.current.cancelFeeNotShown;
    final fee = terms.fee;
    if (fee != null) return L10n.current.cancelFee(_fee(fee));
    if (terms.freeForNow) {
      return L10n.current.freeToCancelUntil(_freeUntil(terms));
    }
    return L10n.current.freeCancellation;
  }

  /// Cancel sheet detail for [terms]; null when there is none to show.
  static String? cancelTermsBody(ReservationCancelTerms terms) {
    if (!terms.known) return null;
    final fee = terms.fee;
    if (fee != null) {
      // Supervisor S6: no step from the server → no free-cancel end named.
      if (!terms.freeEndKnown) return L10n.current.cancelCostsNow(_fee(fee));
      return L10n.current.freeEndedPayNow(
        _freeUntil(terms),
        window(terms.window),
        _fee(fee),
      );
    }
    if (terms.freeForNow) {
      return L10n.current.freeThatIsBefore(
        window(terms.window),
        _fee(terms.lateFee),
      );
    }
    return L10n.current.noFeeToCancel;
  }

  /// "Things to know" cancellation line.
  static String cancellationSummary(ReservationCancelTerms terms) {
    if (!terms.known) return L10n.current.cancelFeeNotShown;
    final fee = terms.fee;
    if (fee != null) {
      if (!terms.freeEndKnown) return L10n.current.cancelCostsNow(_fee(fee));
      return L10n.current.freeEndedCostsNow(
        _freeUntil(terms),
        window(terms.window),
        _fee(fee),
      );
    }
    if (!terms.lateFee.isPositive) return L10n.current.freeAnyTime;
    if (terms.freeForNow) {
      return L10n.current.freeUntilThen(
        _freeUntil(terms),
        window(terms.window),
        _fee(terms.lateFee),
      );
    }
    return L10n.current.noFeeToCancel;
  }

  /// LOW 12: "Free change and cancel more than 1 hour before pickup", from
  /// the zone's `booking.freeChangeBeforeMin` (contract
  /// bookLater.texts.freeRule, unchanged). v0.18.49 Q10: when the category
  /// is known ([rule] of `cancelFees.reservation[category]` and the ride's
  /// [fare]), what a late cancel costs, in the contract's words
  /// (afterTestRules.bookedCancel.apps).
  static String freeRule(int minutes, {FeeRule? rule, Money? fare}) {
    final l = L10n.current;
    final time = minutes % 60 == 0 && minutes > 0
        ? l.freeRuleHours(minutes ~/ 60)
        : l.durMin('$minutes');
    final free = l.bookingFreeRule(time);
    if (rule != null && fare != null && rule.freeMin > 0) {
      final fee = CancelFeeCalculator.reservation(rule, fare, rule.freeMin - 1);
      if (fee.isPositive) {
        return '$free. ${l.bookingCancelCosts('${rule.freeMin}', money(fee))}.';
      }
    }
    return free;
  }

  /// The admin cancel rule in one line, for the terms page.
  static String cancelRule(ScheduledRideRules rules) {
    if (!rules.lateCancelFee.isPositive) {
      return L10n.current.scheduledCancelFree;
    }
    return L10n.current.cancelRuleText(
      window(rules.freeCancelWindow),
      money(rules.lateCancelFee),
    );
  }

  /// The cancel rule [terms] apply (rider-u169): the ride's own window
  /// and late fee, which may be its ride type's rule.
  static String cancelRuleOf(ReservationCancelTerms terms) {
    if (!terms.known) return L10n.current.cancelFeeNotShown;
    if (!terms.lateFee.isPositive) {
      return L10n.current.scheduledCancelFree;
    }
    return L10n.current.cancelRuleText(
      window(terms.window),
      money(terms.lateFee),
    );
  }

  static String get driverChangedTitle => L10n.current.driverChangedTitle;

  static String driverChangedBody(
    ReservationDriver previous,
    ReservationDriver current,
  ) {
    return L10n.current.driverChangedBody(
      previous.displayFirstName,
      current.displayFirstName,
    );
  }

  static String get driverLeftTitle => L10n.current.driverLeftTitle;

  /// [showName] false: the leaving driver was never shown (rider-u163).
  static String driverLeftBody(
    ReservationDriver previous, {
    bool showName = true,
  }) {
    if (!showName) return L10n.current.driverLeftBodyUnnamed;
    return L10n.current.driverLeftBody(previous.displayFirstName);
  }
}
