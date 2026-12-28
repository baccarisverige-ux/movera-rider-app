import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/trips/domain/trip.dart';
import 'package:movera_rider/shared/formatters/name_format.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/l10n/l10n.dart';

class ReservationPlace {
  const ReservationPlace({
    required this.label,
    this.subtitle,
    this.lat,
    this.lng,
  });

  final String label;
  final String? subtitle;
  final double? lat;
  final double? lng;

  ReservationPlace copyWith({
    String? label,
    String? subtitle,
    double? lat,
    double? lng,
  }) {
    return ReservationPlace(
      label: label ?? this.label,
      subtitle: subtitle ?? this.subtitle,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    if (subtitle != null) 'subtitle': subtitle,
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
  };

  static ReservationPlace? tryParse(dynamic raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return ReservationPlace(label: raw.trim());
    }
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final label = (map['label'] as String?)?.trim() ?? '';
    if (label.isEmpty) return null;
    return ReservationPlace(
      label: label,
      subtitle: map['subtitle'] as String?,
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
    );
  }
}

class ReservationDriver {
  const ReservationDriver({
    required this.firstName,
    this.id,
    this.rating,
    this.vehicle,
    this.vehicleColor,
    this.plate,
    this.photoAsset,
  });

  final String firstName;

  /// Dispatch's id for the driver, when it sends one.
  final String? id;
  final double? rating;
  final String? vehicle;
  final String? vehicleColor;
  final String? plate;
  final String? photoAsset;

  String get normalizedFirstName => firstName.trim();

  bool get hasFirstName => normalizedFirstName.isNotEmpty;

  String get displayFirstName =>
      hasFirstName ? normalizedFirstName : L10n.current.driver;

  String get initial => initialFromName(normalizedFirstName);

  /// "Black Volvo XC40", or null when dispatch sent no car.
  String? get carLabel {
    final car = vehicle?.trim() ?? '';
    if (car.isEmpty) return null;
    final color = vehicleColor?.trim() ?? '';
    return color.isEmpty ? car : '$color $car';
  }

  /// Same person: by id when both have one, else by name and plate.
  bool isSameAs(ReservationDriver other) {
    if (id != null && other.id != null) return id == other.id;
    return normalizedFirstName == other.normalizedFirstName &&
        plate == other.plate;
  }

  Map<String, dynamic> toJson() => {
    'firstName': firstName,
    if (id != null) 'id': id,
    if (rating != null) 'rating': rating,
    if (vehicle != null) 'vehicle': vehicle,
    if (vehicleColor != null) 'vehicleColor': vehicleColor,
    if (plate != null) 'plate': plate,
    if (photoAsset != null) 'photoAsset': photoAsset,
  };

  static ReservationDriver? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    String? text(Object? value) {
      final clean = value is String ? value.trim() : '';
      return clean.isEmpty ? null : clean;
    }

    final name = text(map['firstName']) ?? '';
    if (name.isEmpty) return null;
    // G31 run 2: the server's driver summary carries the car as an object
    // ({vehicleId, make, model, color, plate, categoryId}); older answers
    // and the device copy carry the flat text fields.
    final car = map['vehicle'];
    final carMap = car is Map ? car : const <String, Object?>{};
    final makeModel = [
      text(carMap['make']),
      text(carMap['model']),
    ].whereType<String>().join(' ');
    final rating = map['rating'];
    return ReservationDriver(
      firstName: name,
      id: text(map['id']),
      rating: rating is num ? rating.toDouble() : null,
      vehicle: car is Map ? (makeModel.isEmpty ? null : makeModel) : text(car),
      vehicleColor: text(map['vehicleColor']) ?? text(carMap['color']),
      plate: text(map['plate']) ?? text(carMap['plate']),
      photoAsset: text(map['photoAsset']),
    );
  }
}

class ReservationDraft {
  const ReservationDraft({
    required this.scheduledPickupAt,
    required this.pickup,
    required this.destination,
    required this.categoryId,
    required this.categoryName,
    required this.categoryImage,
    required this.price,
    required this.paymentMethod,
    this.paymentBrand,
    this.cardCheck,
    this.walletMethodId,
    this.cardHoldShown,
    this.passengerCount = 4,
    this.currency = 'SEK',
    this.estimatedDropoffAt,
    this.note,
    this.parentReservationId,
    this.timeZone,
    this.stops = const <ReservationPlace>[],
    this.walletFirst = true,
    this.agreedQuoteId,
    this.priceAccepted = false,
    this.guestName,
    this.moveraDiscountMinor = 0,
    this.anotherCar = false,
  });

  /// v0.18.247 (contract.json#bookLater.sameBooked): the rider really wants
  /// one more car for the same later ride, sent as `anotherCar: true`.
  final bool anotherCar;

  /// PROMOTIONS price (contract 0.18.213): what the server's applied
  /// discount takes off [price] on the quote the rider saw, in minor units
  /// of [currency]. [price] stays the quote's full total; the rider is
  /// shown [payPrice]. 0: none.
  final int moveraDiscountMinor;

  /// What the rider pays: [price] less [moveraDiscountMinor].
  double get payPrice =>
      TripDiscount.payMajor(price, moveraDiscountMinor, currency);

  /// v0.18.205 (contract.json#guestBooking): who rides when not the
  /// account holder, sent as `guestName`; null = the holder.
  final String? guestName;

  /// Fix job 5 (contract v0.18.33, owner Q6): the rider's per-ride wallet
  /// switch, sent as `walletFirst` (starts on).
  final bool walletFirst;

  /// v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
  /// rider saw, sent as `agreedQuoteId`; null sends none (older behaviour).
  final String? agreedQuoteId;

  /// v0.18.174: the rider said yes to a higher price (`priceAccepted`).
  final bool priceAccepted;

  /// The pickup instant. With a [timeZone] it is the instant of the
  /// rider's pick in that zone's wall-clock time (rider-63).
  final DateTime scheduledPickupAt;
  final ReservationPlace pickup;
  final ReservationPlace destination;
  final String categoryId;
  final String categoryName;
  final String categoryImage;
  final int passengerCount;
  final double price;
  final String currency;

  /// The method's name as the rider reads it ("Visa •••• 4242").
  final String paymentMethod;

  /// The method itself (`cash`, `card:<id>`, `apple`, ...): what is sent.
  /// Never read from [paymentMethod]; null = only Pay in car can be booked.
  final String? paymentBrand;

  /// The bank-checked PaymentIntent of the repeat after a 402.
  final String? cardCheck;

  /// The payment method the Apple Pay / Google Pay sheet gave.
  final String? walletMethodId;

  /// The card hold the rider saw above Confirm.
  final Money? cardHoldShown;
  final DateTime? estimatedDropoffAt;
  final String? note;
  final String? parentReservationId;

  /// The pickup zone's IANA time zone (Q9), or null for a ride booked in
  /// device-local time.
  final String? timeZone;

  /// rider-r4-28: the stops between pickup and destination, in order, that
  /// [price] was quoted for (contract §2, request `stops: Place[]`).
  final List<ReservationPlace> stops;

  /// The pickup as the rider picked it: the zone's wall-clock time.
  DateTime get pickupWallTime => zoneWallTime(scheduledPickupAt, timeZone);
}

/// [instant] as wall-clock time in [timeZone] (rider-63, owner decision 9:
/// a [ZoneClock.wallTime], whatever the phone's time zone); without a zone,
/// [instant] in the device's time zone (a ride saved before rides kept
/// their zone, shown as it always was).
DateTime zoneWallTime(DateTime instant, String? timeZone) => timeZone == null
    ? instant.toLocal()
    : ZoneClock.wallTime(timeZone, instant);

class ReservationPriceChange {
  const ReservationPriceChange({
    required this.previous,
    required this.next,
    this.currency = 'SEK',
  });

  /// Whole units of [currency] (the ride's).
  final double previous;
  final double next;
  final String currency;

  double get delta => next - previous;

  /// rider-j8-4: no change at the precision the difference is shown in:
  /// every currency is shown to its minor unit (price format, owner
  /// 2026-11-14), so any change of an öre, a cent or a millime is real.
  bool get unchanged =>
      Money.fromLegacyMajor(next, currency).amountMinor ==
      Money.fromLegacyMajor(previous, currency).amountMinor;

  String get summary {
    if (unchanged) return L10n.current.resPriceUnchanged;
    final amount = formatMajor(delta.abs(), currency);
    if (delta > 0) return L10n.current.resCostsMore(amount);
    return L10n.current.resCostsLess(amount);
  }
}

class ReservationPatch {
  const ReservationPatch({
    this.scheduledPickupAt,
    this.estimatedDropoffAt,
    this.pickup,
    this.destination,
    this.categoryId,
    this.categoryName,
    this.categoryImage,
    this.passengerCount,
    this.paymentMethod,
    this.price,
    this.currency,
    this.note,
    this.status,
    this.driver,
    this.clearDriver = false,
    this.previousDriver,
    this.timeZone,
    this.stops,
    this.agreedQuoteId,
    this.priceAccepted = false,
    this.moveraDiscountMinor,
  });

  /// PROMOTIONS price (0.18.213): the applied discount of the quote
  /// [price] comes from, in minor units; it changes with [price].
  final int? moveraDiscountMinor;

  /// v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
  /// rider saw, sent as `agreedQuoteId`; null sends none (older behaviour).
  final String? agreedQuoteId;

  /// v0.18.174: the rider said yes to a higher price (`priceAccepted`).
  final bool priceAccepted;

  final DateTime? scheduledPickupAt;
  final DateTime? estimatedDropoffAt;
  final ReservationPlace? pickup;
  final ReservationPlace? destination;
  final String? categoryId;
  final String? categoryName;
  final String? categoryImage;
  final int? passengerCount;
  final String? paymentMethod;
  final double? price;

  /// ISO-4217 code of [price], when it changes with it.
  final String? currency;
  final String? note;
  final ReservationStatus? status;
  final ReservationDriver? driver;
  final bool clearDriver;

  /// The driver who handed this ride over, when the driver changes.
  final ReservationDriver? previousDriver;

  /// The pickup zone of a new [scheduledPickupAt] (rider-63).
  final String? timeZone;

  /// The route's stops, when the route changes; empty removes them. Null:
  /// unchanged.
  final List<ReservationPlace>? stops;
}

class Reservation {
  const Reservation({
    required this.reservationId,
    required this.createdAt,
    required this.scheduledPickupAt,
    required this.pickup,
    required this.destination,
    required this.categoryId,
    required this.categoryName,
    required this.categoryImage,
    required this.price,
    required this.paymentMethod,
    this.paymentBrand,
    required this.status,
    this.passengerCount = 4,
    this.currency = 'SEK',
    this.estimatedDropoffAt,
    this.driver,
    this.note,
    this.cancellationReason,
    this.cancellationActor,
    this.cancelledAt,
    this.policyVersion,
    this.parentReservationId,
    this.previousDriver,
    this.cancellationFee,
    this.noShowReversed = false,
    this.refundedToWallet,
    this.endedEarly = false,
    this.chargedFare,
    this.receiptTotal,
    this.cardOffMinor = 0,
    this.cardRenewal,
    this.paymentFailed = false,
    this.timeZone,
    this.stops = const <ReservationPlace>[],
    this.cancelPreview,
    this.assignedByServer = false,
    this.endPlace,
    this.moveraDiscountMinor = 0,
  });

  /// TRIP END (owner 2026-12-10): where the trip really finished, from the
  /// server's optional `endLocation {lat, lng, address?}` (an ended-early
  /// trip stops short of [destination]); null when the server sent none.
  final ReservationPlace? endPlace;

  /// PROMOTIONS price (contract 0.18.213): what Movera takes off this
  /// booked ride's fare, from the trip's own Movera-paid `discount` fare
  /// line (held at booking), in minor units of [currency]. [price] stays
  /// the full fare (cancel fees count from it). 0: none.
  final int moveraDiscountMinor;

  /// What the rider pays: [price] less [moveraDiscountMinor]; [price]
  /// itself without a discount.
  double get payPrice =>
      TripDiscount.payMajor(price, moveraDiscountMinor, currency);

  /// v0.18.152 (contract.json#bookLater.liveFixes.driverShown): the
  /// server's `TripProjection.driverAssigned` — a list driver holds this
  /// booked ride and the rider gets no driver details until he drives to
  /// the pickup. Home's chrono shows its "driver assigned" check from it.
  final bool assignedByServer;

  /// v0.18.92 (BQ-M22): the server's `cancelPreview` of this booked ride
  /// (what a cancel costs now and from `freeUntil` on); null from an older
  /// server or a ride kept on the device.
  final CancelPreview? cancelPreview;

  final String reservationId;
  final DateTime createdAt;
  final DateTime scheduledPickupAt;
  final DateTime? estimatedDropoffAt;
  final ReservationPlace pickup;
  final ReservationPlace destination;
  final String categoryId;
  final String categoryName;
  final String categoryImage;
  final int passengerCount;
  final double price;
  final String currency;
  final String paymentMethod;

  /// The method itself as the server keeps it (`cash`, `card:<id>`,
  /// `apple`, ...); null: a ride kept without it.
  final String? paymentBrand;
  final ReservationStatus status;
  final ReservationDriver? driver;
  final String? note;
  final String? cancellationReason;
  final TripCancellationActor? cancellationActor;
  final DateTime? cancelledAt;
  final String? policyVersion;
  final String? parentReservationId;

  /// The driver who accepted this ride before the current one, or before
  /// the search for a new one. Kept so the rider is told the driver changed.
  final ReservationDriver? previousDriver;

  /// The fee the rider agreed to when cancelling late, if any.
  final Money? cancellationFee;

  /// G6 (v0.18.8 `cancellation.reversal`): an admin reversed the no-show,
  /// so the rider owes no fee.
  final bool noShowReversed;

  /// G6: the paid no-show fee went back to the wallet on the reversal.
  final Money? refundedToWallet;

  /// UI-01: the rider ended the trip on board (contract `end_early`). The
  /// ride is `cancelled`, but they paid for the distance driven.
  final bool endedEarly;

  /// What the server said the rider pays, when known (an ended-early
  /// trip's final `fare`). Null: only [price], the booked price, is known.
  final Money? chargedFare;

  /// What the ride's receipt says the rider paid, by the server's own numbers
  /// (the total less Movera's part). Null: not paid, or not known.
  final Money? receiptTotal;

  /// What the rider paid for the ended ride, as its receipt says (owner
  /// 2026-12-25): the fee of a cancelled ride that stands, else
  /// [receiptTotal], else [chargedFare]. Null: only [price] is known.
  Money? get paid => feePaid ?? receiptTotal ?? chargedFare;

  /// The fee of a cancelled ride; null without one, or when it was paid back.
  Money? get feePaid => switch (cancellationFee) {
    final fee? when status.isCancelled && fee.isPositive && !noShowReversed =>
      fee,
    _ => null,
  };

  /// rider-37: the trip was completed but its payment failed (contract
  /// `paymentStatus: failed`). History lists it as completed and says so.
  final bool paymentFailed;

  /// Plan job 3: what the promotion takes off a card ride from boarding on,
  /// checked against the server's `cardPart` (`TripDiscount.cardOffOf`).
  final int cardOffMinor;

  /// Decision 122 (contract 0.18.252): the state of a refused new hold
  /// (`TripProjection.cardRenewal`); null while the hold is fine.
  final CardRenewal? cardRenewal;

  /// rider-63: the pickup zone's IANA time zone. [scheduledPickupAt] and
  /// [estimatedDropoffAt] are instants; screens show them as this zone's
  /// wall-clock time. Null: an older ride booked in device-local time.
  final String? timeZone;

  /// rider-r4-28: the booked stops, in order (contract `stops: Place[]`).
  /// Empty for a ride without stops, and for one saved before rides kept
  /// them.
  final List<ReservationPlace> stops;

  /// The pickup time as the rider booked it, in the pickup zone.
  DateTime get pickupWallTime => zoneWallTime(scheduledPickupAt, timeZone);

  /// The drop-off estimate in the pickup zone's wall-clock time.
  DateTime? get dropoffWallTime {
    final dropoff = estimatedDropoffAt;
    return dropoff == null ? null : zoneWallTime(dropoff, timeZone);
  }

  /// Owner decision 9: a ride saved before rides kept their pickup zone
  /// gets the zone of its pickup point (as Book later picks it
  /// at booking). Its instant stays as it was always read (an offset-less
  /// legacy value is device-local, as it was written); only how it is shown
  /// changes, to the pickup zone's clock. A ride with no pickup point keeps
  /// the device's time zone.
  Reservation withPickupZone() {
    final lat = pickup.lat;
    final lng = pickup.lng;
    if (timeZone != null || lat == null || lng == null) return this;
    return copyWith(timeZone: RiderZones.at(lat, lng).timeZone);
  }

  /// A driver is really on the ride: his details are known, or the server
  /// says a driver holds it (v0.18.152 [assignedByServer], no details yet).
  bool get driverAssigned =>
      status.hasDriver && (driver != null || assignedByServer);

  bool get isSearchingDriver => status.isSearchingDriver;

  bool get revealsDriver => status.isDriverOnTheWay && driver != null;

  bool get hasPreferences => note != null && note!.trim().isNotEmpty;

  /// A different driver now has the ride than the one who accepted first.
  bool get driverChanged {
    final current = driver;
    final before = previousDriver;
    return current != null && before != null && !current.isSameAs(before);
  }

  Reservation copyWith({
    DateTime? scheduledPickupAt,
    DateTime? estimatedDropoffAt,
    ReservationPlace? pickup,
    ReservationPlace? destination,
    String? categoryId,
    String? categoryName,
    String? categoryImage,
    int? passengerCount,
    double? price,
    int? moveraDiscountMinor,
    String? currency,
    String? paymentMethod,
    ReservationStatus? status,
    ReservationDriver? driver,
    String? note,
    String? cancellationReason,
    TripCancellationActor? cancellationActor,
    DateTime? cancelledAt,
    String? policyVersion,
    String? parentReservationId,
    bool clearDriver = false,
    ReservationDriver? previousDriver,
    Money? cancellationFee,
    bool? noShowReversed,
    Money? refundedToWallet,
    bool? endedEarly,
    Money? chargedFare,
    Money? receiptTotal,
    bool? paymentFailed,
    int? cardOffMinor,
    CardRenewal? cardRenewal,
    String? timeZone,
    List<ReservationPlace>? stops,
    bool? assignedByServer,
    ReservationPlace? endPlace,
  }) {
    return Reservation(
      reservationId: reservationId,
      createdAt: createdAt,
      scheduledPickupAt: scheduledPickupAt ?? this.scheduledPickupAt,
      estimatedDropoffAt: estimatedDropoffAt ?? this.estimatedDropoffAt,
      pickup: pickup ?? this.pickup,
      destination: destination ?? this.destination,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      categoryImage: categoryImage ?? this.categoryImage,
      passengerCount: passengerCount ?? this.passengerCount,
      price: price ?? this.price,
      moveraDiscountMinor: moveraDiscountMinor ?? this.moveraDiscountMinor,
      currency: currency ?? this.currency,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      // Another method's name never keeps this one's id.
      paymentBrand: paymentMethod == null ? paymentBrand : null,
      status: status ?? this.status,
      driver: clearDriver ? null : (driver ?? this.driver),
      note: note ?? this.note,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      cancellationActor: cancellationActor ?? this.cancellationActor,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      policyVersion: policyVersion ?? this.policyVersion,
      parentReservationId: parentReservationId ?? this.parentReservationId,
      previousDriver: previousDriver ?? this.previousDriver,
      cancellationFee: cancellationFee ?? this.cancellationFee,
      noShowReversed: noShowReversed ?? this.noShowReversed,
      refundedToWallet: refundedToWallet ?? this.refundedToWallet,
      endedEarly: endedEarly ?? this.endedEarly,
      chargedFare: chargedFare ?? this.chargedFare,
      receiptTotal: receiptTotal ?? this.receiptTotal,
      paymentFailed: paymentFailed ?? this.paymentFailed,
      // It belongs to one price: a new price needs a new check.
      cardOffMinor: cardOffMinor ?? (price == null ? this.cardOffMinor : 0),
      cardRenewal: cardRenewal ?? this.cardRenewal,
      timeZone: timeZone ?? this.timeZone,
      stops: stops ?? this.stops,
      assignedByServer: assignedByServer ?? this.assignedByServer,
      endPlace: endPlace ?? this.endPlace,
      // BQ-M22: the server's preview holds for this pickup time, price and
      // state only; a copy that changes one of them waits for the next read.
      cancelPreview:
          scheduledPickupAt == null && price == null && status == null
          ? cancelPreview
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'reservationId': reservationId,
    // rider-j8-5: instants (WireTime, RFC 3339 UTC), never an offset-less
    // local time that a device time-zone change would move.
    'createdAt': WireTime.format(createdAt),
    'scheduledPickupAt': WireTime.format(scheduledPickupAt),
    if (estimatedDropoffAt != null)
      'estimatedDropoffAt': WireTime.format(estimatedDropoffAt!),
    'pickup': pickup.toJson(),
    'destination': destination.toJson(),
    'categoryId': categoryId,
    'categoryName': categoryName,
    'categoryImage': categoryImage,
    'passengerCount': passengerCount,
    'price': price,
    if (moveraDiscountMinor > 0) 'moveraDiscountMinor': moveraDiscountMinor,
    'currency': currency,
    'paymentMethod': paymentMethod,
    'paymentBrand': ?paymentBrand,
    'status': status.name,
    if (driver != null) 'driver': driver!.toJson(),
    if (note != null) 'note': note,
    if (cancellationReason != null) 'cancellationReason': cancellationReason,
    if (cancellationActor != null) 'cancellationActor': cancellationActor!.name,
    if (cancelledAt != null) 'cancelledAt': cancelledAt!.toIso8601String(),
    if (policyVersion != null) 'policyVersion': policyVersion,
    if (parentReservationId != null) 'parentReservationId': parentReservationId,
    if (previousDriver != null) 'previousDriver': previousDriver!.toJson(),
    if (cancellationFee != null) 'cancellationFee': cancellationFee!.toJson(),
    if (noShowReversed) 'noShowReversed': true,
    if (refundedToWallet != null)
      'refundedToWallet': refundedToWallet!.toJson(),
    if (endedEarly) 'endedEarly': true,
    if (chargedFare != null) 'chargedFare': chargedFare!.toJson(),
    if (receiptTotal != null) 'receiptTotal': receiptTotal!.toJson(),
    if (paymentFailed) 'paymentFailed': true,
    if (cardOffMinor > 0) 'cardOffMinor': cardOffMinor,
    if (cardRenewal != null) 'cardRenewal': cardRenewal!.toJson(),
    if (timeZone != null) 'timeZone': timeZone,
    if (stops.isNotEmpty) 'stops': [for (final stop in stops) stop.toJson()],
    if (assignedByServer) 'driverAssigned': true,
    if (endPlace != null) 'endPlace': endPlace!.toJson(),
  };

  /// A stored [endPlace]: the label may be empty (no address, a point).
  static ReservationPlace? _endPlace(Object? raw) {
    if (raw is! Map) return null;
    final lat = raw['lat'];
    final lng = raw['lng'];
    final label = raw['label'];
    if (lat is! num && lng is! num && (label is! String || label.isEmpty)) {
      return null;
    }
    return ReservationPlace(
      label: label is String ? label : '',
      lat: lat is num ? lat.toDouble() : null,
      lng: lng is num ? lng.toDouble() : null,
    );
  }

  static Reservation? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    try {
      final map = Map<String, dynamic>.from(raw);
      final id =
          (map['reservationId'] as String?)?.trim() ??
          (map['id'] as String?)?.trim() ??
          '';
      if (id.isEmpty) return null;
      final pickup = ReservationPlace.tryParse(map['pickup']);
      final destination = ReservationPlace.tryParse(map['destination']);
      if (pickup == null || destination == null) return null;
      // The pickup and drop-off read back as device-local times of the
      // stored instants; a legacy value with no offset is read as local,
      // as it was written. createdAt is only compared, so it stays as
      // stored.
      final created = DateTime.tryParse(map['createdAt'] as String? ?? '');
      final pickupAt = _localTime(map['scheduledPickupAt'] ?? map['pickupAt']);
      if (created == null || pickupAt == null) return null;
      final rawStatus = map['status'] as String?;
      final status = rawStatus == null
          ? ReservationStatus.scheduled
          : ReservationStatus.tryParse(rawStatus);
      if (status == null) return null;
      return Reservation(
        reservationId: id,
        createdAt: created,
        scheduledPickupAt: pickupAt,
        estimatedDropoffAt: _localTime(map['estimatedDropoffAt']),
        pickup: pickup,
        destination: destination,
        categoryId: CategoryIds.canonical(
          (map['categoryId'] as String?) ?? CategoryIds.economy,
        ),
        categoryName: (map['categoryName'] as String?) ?? 'Movera',
        categoryImage:
            (map['categoryImage'] as String?) ??
            'assets/images/rides/movera.webp',
        passengerCount: (map['passengerCount'] as num?)?.toInt() ?? 4,
        price: (map['price'] as num?)?.toDouble() ?? 0,
        moveraDiscountMinor: switch (map['moveraDiscountMinor']) {
          final num off when off > 0 => off.round(),
          _ => 0,
        },
        currency: (map['currency'] as String?) ?? 'SEK',
        paymentMethod: (map['paymentMethod'] as String?) ?? 'Apple Pay',
        paymentBrand: map['paymentBrand'] as String?,
        status: status,
        driver: ReservationDriver.tryParse(map['driver']),
        note: map['note'] as String?,
        cancellationReason: map['cancellationReason'] as String?,
        cancellationActor: _parseCancellationActor(
          map['cancellationActor'] as String?,
        ),
        cancelledAt: DateTime.tryParse(map['cancelledAt'] as String? ?? ''),
        policyVersion: map['policyVersion'] as String?,
        parentReservationId: map['parentReservationId'] as String?,
        previousDriver: ReservationDriver.tryParse(map['previousDriver']),
        cancellationFee: Money.fromWire(map['cancellationFee']),
        noShowReversed: map['noShowReversed'] == true,
        refundedToWallet: Money.fromWire(map['refundedToWallet']),
        endedEarly: map['endedEarly'] == true,
        chargedFare: Money.fromWire(map['chargedFare']),
        receiptTotal: Money.fromWire(map['receiptTotal']),
        paymentFailed: map['paymentFailed'] == true,
        cardOffMinor: switch (map['cardOffMinor']) {
          final int minor when minor > 0 => minor,
          _ => 0,
        },
        cardRenewal: CardRenewal.fromWire(map['cardRenewal']),
        timeZone: map['timeZone'] as String?,
        assignedByServer: map['driverAssigned'] == true,
        endPlace: _endPlace(map['endPlace']),
        stops: [
          if (map['stops'] case final List stops)
            ...stops
                .map(ReservationPlace.tryParse)
                .whereType<ReservationPlace>(),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

DateTime? _localTime(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toLocal() : null;

TripCancellationActor? _parseCancellationActor(String? name) {
  if (name == null) return null;
  for (final actor in TripCancellationActor.values) {
    if (actor.name == name) return actor;
  }
  return null;
}
