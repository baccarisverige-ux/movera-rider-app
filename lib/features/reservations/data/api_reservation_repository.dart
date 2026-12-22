import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/features/reservations/data/reservation_policy_catalog.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/domain/reservation_policy.dart';
import 'package:movera_rider/features/reservations/domain/reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/trips/domain/trip.dart';
import 'package:movera_rider/features/booking/application/ride_profile_wire.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract v0.18.17 Book later (`contract.json#bookLater.rider`, owner
/// 2026-11-03): the rider's booked rides are the server's trips of kind
/// `scheduled`. Booking takes a fresh scheduled quote (`POST /quotes`
/// kind scheduled) and books it (`POST /trips`); a change takes a new
/// quote and `POST /trips/{id}/reschedule`; a cancel is
/// `POST /trips/{id}/cancel`. The list is `GET /rider/trips?kind=scheduled`.
///
/// When Book later is off, the app keeps [DisabledReservationRepository].
class ApiReservationRepository
    implements ReservationRepository, ServerBackedRepository {
  ApiReservationRepository({
    required ApiClient api,
    ReservationPolicy? policy,
    this.categoryLabel,
    this.cardName,
  }) : _api = api,
       _policy = policy;

  static const listPath = '/api/v1/rider/trips?kind=scheduled&limit=100';
  static const quotesPath = '/api/v1/quotes';
  static const tripsPath = '/api/v1/trips';

  final ApiClient _api;
  final ReservationPolicy? _policy;

  /// The saved card's own name ("Visa •••• 4242") of a `card:<id>` brand;
  /// null = not one of the rider's saved cards.
  final String? Function(String brand)? cardName;

  /// The catalog's category names; null shows the category id.
  final String Function(String categoryId)? categoryLabel;

  final Map<String, Reservation> _byId = {};
  final Map<String, int> _versions = {};

  @override
  List<Reservation> get cached {
    final list = _byId.values.toList()
      ..sort((a, b) => a.scheduledPickupAt.compareTo(b.scheduledPickupAt));
    return List.unmodifiable(list);
  }

  @override
  ReservationPolicy get policy => _policy ?? ReservationPolicyCatalog.current;

  @override
  Future<void> hydrate() async {
    final page = await _api.get(listPath);
    final items = page['items'];
    if (items is! List) return;
    _byId.clear();
    for (final raw in items) {
      if (raw is! Map) continue;
      final trip = Map<String, dynamic>.from(raw);
      if (trip['kind'] != 'scheduled') continue;
      _keep(trip);
    }
  }

  @override
  void clearLocal() {
    _byId.clear();
    _versions.clear();
  }

  /// A fresh scheduled quote for the ride: the price the server books at.
  /// It must be the price the rider saw ([shown], whole units of
  /// [currency]); a different one throws [ScheduledQuoteRequiredException]
  /// so the screen prices it again and the rider sees the new price.
  Future<Map<String, dynamic>> _quote({
    required String categoryId,
    required DateTime at,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    required List<ReservationPlace> stops,
    required double shown,
    required String currency,
    required String paymentBrand,
    int shownDiscountMinor = 0,
  }) async {
    final body = scheduledQuoteBody(
      categoryId: categoryId,
      at: at,
      pickup: pickup,
      destination: destination,
      stops: stops,
      paymentBrand: paymentBrand,
    );
    final answer = await _refusals(() => _api.post(quotesPath, body: body));
    final quotes = answer['quotes'];
    final category = CategoryIds.canonical(categoryId);
    if (quotes is! List) throw ScheduledQuoteRequiredException(categoryId);
    for (final raw in quotes) {
      if (raw is! Map || raw['categoryId'] != category) continue;
      final total = Money.fromWire(raw['total']);
      if (total == null) break;
      if (total.amountMinor !=
          Money.fromLegacyMajor(shown, currency).amountMinor) {
        throw ScheduledQuoteRequiredException(categoryId);
      }
      // PROMOTIONS price (0.18.213): the rider books what they were shown.
      // The quote booked must take the same discount off as the one the
      // rider saw ([shownDiscountMinor]); a discount that is gone (or
      // new) is priced again and, when it costs more, asked first.
      final applied = AppliedDiscount.fromWire(raw['appliedDiscount']);
      final off = applied == null || applied.amount.currency != total.currency
          ? 0
          : applied.amount.amountMinor > total.amountMinor
          ? total.amountMinor
          : applied.amount.amountMinor;
      if (off != shownDiscountMinor) {
        throw ScheduledQuoteRequiredException(categoryId);
      }
      return {...body, 'quoteId': raw['quoteId'], 'categoryId': category};
    }
    throw ScheduledQuoteRequiredException(categoryId);
  }

  /// v0.18.174 (contract.json#priceChangeAsk): `agreedQuoteId` (the quote
  /// the rider saw) and, when they accepted a higher price, `priceAccepted`.
  static Map<String, dynamic> priceChangeAskBody(
    String? agreedQuoteId,
    bool priceAccepted,
  ) => {
    if (agreedQuoteId != null) 'agreedQuoteId': agreedQuoteId,
    if (agreedQuoteId != null && priceAccepted) 'priceAccepted': true,
  };

  /// `POST /quotes` for a booked ride (kind scheduled, its pickup instant).
  static Map<String, dynamic> scheduledQuoteBody({
    required String categoryId,
    required DateTime at,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    required List<ReservationPlace> stops,
    required String paymentBrand,
  }) {
    Map<String, dynamic> place(ReservationPlace p) {
      final lat = p.lat;
      final lng = p.lng;
      if (lat == null || lng == null) {
        throw StateError('a booked ride needs points for its places');
      }
      return ApiQuoteRepository.contractPlace(lat, lng, p.label);
    }

    return {
      'pickup': place(pickup),
      'dropoff': place(destination),
      'stops': [for (final stop in stops) place(stop)],
      'categoryIds': [CategoryIds.canonical(categoryId)],
      'kind': 'scheduled',
      'scheduledAt': WireTime.format(at.toUtc()),
      'paymentMethod': contractPaymentMethodOf(paymentBrand),
    };
  }

  /// The method [draft] books with. A draft without one can only be Pay in
  /// car; anything else stops the booking (never another method silently).
  static String _brandOf(ReservationDraft draft) =>
      draft.paymentBrand ??
      (L10n.isCashLabel(draft.paymentMethod)
          ? 'cash'
          : throw UnknownPaymentMethodException(draft.paymentMethod));

  @override
  Future<Reservation> createReservation(ReservationDraft draft) async {
    final brand = _brandOf(draft);
    // Whatever way a draft came here: only what a later ride offers.
    if (!LaterRideMethods.offers(brand)) {
      throw UnknownPaymentMethodException(brand);
    }
    final quoted = await _quote(
      categoryId: draft.categoryId,
      at: draft.scheduledPickupAt,
      pickup: draft.pickup,
      destination: draft.destination,
      stops: draft.stops,
      shown: draft.price,
      shownDiscountMinor: draft.moveraDiscountMinor,
      currency: draft.currency,
      paymentBrand: brand,
    );
    // v0.18.227 BUSINESS-ALL-METHODS: the Business switch at booking time.
    final rideProfile = await RideProfileWire.now();
    final trip = await _refusals(
      () => _api.post(
        tripsPath,
        body: {
          'quoteId': quoted['quoteId'],
          'categoryId': quoted['categoryId'],
          'pickup': quoted['pickup'],
          'dropoff': quoted['dropoff'],
          'stops': quoted['stops'],
          'kind': 'scheduled',
          'scheduledAt': quoted['scheduledAt'],
          // The same fields as a ride now (tripPaymentFields).
          ...tripPaymentFields(
            brand: brand,
            cardCheck: draft.cardCheck,
            methodId: draft.walletMethodId,
            cardHoldShown: draft.cardHoldShown,
          ),
          // Fix job 5 (v0.18.33, owner Q6): the per-ride wallet switch.
          'walletFirst': draft.walletFirst || brand == 'wallet',
          if (draft.note != null && draft.note!.trim().isNotEmpty)
            'notes': draft.note!.trim(),
          ...priceChangeAskBody(draft.agreedQuoteId, draft.priceAccepted),
          if (draft.guestName != null) 'guestName': draft.guestName,
          if (rideProfile != null) 'rideProfile': rideProfile,
        },
      ),
    );
    final kept = _keep(trip, draft: draft);
    GuestNames.instance.remember(kept.reservationId, draft.guestName);
    return kept;
  }

  @override
  Future<Reservation> updateReservation(
    String reservationId,
    ReservationPatch patch,
  ) async {
    final current = _byId[reservationId] ?? await getReservation(reservationId);
    if (current == null) throw StateError('No booked ride $reservationId.');
    final quoted = await _quote(
      categoryId: patch.categoryId ?? current.categoryId,
      at: patch.scheduledPickupAt ?? current.scheduledPickupAt,
      pickup: patch.pickup ?? current.pickup,
      destination: patch.destination ?? current.destination,
      stops: patch.stops ?? current.stops,
      shown: patch.price ?? current.price,
      shownDiscountMinor: patch.price == null
          ? current.moveraDiscountMinor
          : patch.moveraDiscountMinor ?? 0,
      currency: patch.currency ?? current.currency,
      // A change of the booking keeps the ride's own method (the server's
      // reschedule has none); another method goes through the switch.
      paymentBrand: current.paymentBrand ?? 'cash',
    );
    final trip = await _refusals(
      () => _withVersion(
        reservationId,
        (version) => _api.post(
          '$tripsPath/${Uri.encodeComponent(reservationId)}/reschedule',
          body: {
            'quoteId': quoted['quoteId'],
            'expectedVersion': version,
            ...priceChangeAskBody(patch.agreedQuoteId, patch.priceAccepted),
          },
        ),
      ),
    );
    return _keep(trip);
  }

  @override
  Future<Reservation> cancelReservation(
    String reservationId, {
    String? reason,
    Money? fee,
  }) async {
    if (!_versions.containsKey(reservationId)) {
      await getReservation(reservationId);
    }
    final trip = await _withVersion(
      reservationId,
      (version) => _api.post(
        '$tripsPath/${Uri.encodeComponent(reservationId)}/cancel',
        body: {
          'expectedVersion': version,
          'reasonCode': riderReasonCode(reason),
        },
      ),
    );
    return _keep(trip);
  }

  /// The rider cancel reasons of the contract; anything else is
  /// `plans_changed`.
  static String riderReasonCode(String? reason) => switch (reason) {
    'wait_too_long' ||
    'driver_too_far' ||
    'wrong_address' ||
    'requested_by_mistake' ||
    'plans_changed' ||
    'other' => reason!,
    _ => 'plans_changed',
  };

  @override
  Future<Reservation?> getReservation(String reservationId) async {
    final trip = await _api.get(
      '$tripsPath/${Uri.encodeComponent(reservationId)}',
    );
    if (trip['tripId'] is! String) return null;
    return _keep(trip);
  }

  @override
  Future<List<Reservation>> getUpcomingReservations() async {
    await hydrate();
    return cached.where((r) => r.status.isUpcoming).toList();
  }

  @override
  Future<List<Reservation>> getRideHistory() async {
    await hydrate();
    return cached.where((r) => !r.status.isUpcoming).toList();
  }

  /// Drivers are given by the server's dispatch only.
  @override
  Future<Reservation> assignDriver(
    String reservationId, {
    ReservationDriver? driver,
  }) async {
    final current = await getReservation(reservationId);
    if (current == null) throw StateError('No booked ride $reservationId.');
    return current;
  }

  /// The server's Book later refusals as [BookLaterRefusedException], with
  /// the zone's number from its answer ("Book at least 15 minutes ahead.").
  static Future<Map<String, dynamic>> _refusals(
    Future<Map<String, dynamic>> Function() call,
  ) async {
    try {
      return await call();
    } on ApiError catch (error) {
      final reason = error.reason;
      if (reason == null ||
          !BookLaterRefusedException.reasons.contains(reason)) {
        rethrow;
      }
      final number = RegExp(r'\d+').firstMatch(error.message)?.group(0);
      throw BookLaterRefusedException(
        reason,
        limit: number == null ? null : int.tryParse(number),
      );
    }
  }

  /// v0.18.32 (contract.json#bookedRideSeen.versionRetry, fix job 2 L3):
  /// sends with the version held; a 409 `version_mismatch` carries the
  /// trip, so its version is kept and the command is sent once more. A
  /// second refusal reaches the rider.
  Future<Map<String, dynamic>> _withVersion(
    String reservationId,
    Future<Map<String, dynamic>> Function(int version) send,
  ) async {
    try {
      return await send(_versions[reservationId] ?? 1);
    } on ApiError catch (error) {
      final fresh = error.projection?['version'];
      if (error.code != 'version_mismatch' || fresh is! num) rethrow;
      _versions[reservationId] = fresh.toInt();
      return send(fresh.toInt());
    }
  }

  Reservation _keep(Map<String, dynamic> trip, {ReservationDraft? draft}) {
    GuestNames.instance.readTrip(trip);
    final reservation = reservationOfTrip(
      trip,
      draft: draft,
      categoryLabel: categoryLabel,
      cardName: cardName,
    );
    _byId[reservation.reservationId] = reservation;
    final version = trip['version'];
    if (version is num) _versions[reservation.reservationId] = version.toInt();
    return reservation;
  }

  /// `TripProjection.status` as the reservation's state.
  static ReservationStatus statusOf(Object? status) => switch (status) {
    'draft' || 'quoted' || 'requested' => ReservationStatus.scheduled,
    'searching' || 'offered' => ReservationStatus.driverAssignmentPending,
    'accepted' => ReservationStatus.driverAssigned,
    'driver_to_pickup' => ReservationStatus.driverEnRoute,
    'arrived' => ReservationStatus.driverArrived,
    'rider_onboard' ||
    'in_trip' ||
    'approaching_dropoff' => ReservationStatus.inProgress,
    'completed' => ReservationStatus.completed,
    _ => ReservationStatus.cancelled,
  };

  /// A server trip (kind scheduled) as the app's [Reservation].
  static Reservation reservationOfTrip(
    Map<String, dynamic> trip, {
    ReservationDraft? draft,
    String Function(String categoryId)? categoryLabel,
    String? Function(String brand)? cardName,
  }) {
    ReservationPlace place(Object? raw, ReservationPlace? fallback) {
      if (raw is Map) {
        return ReservationPlace(
          label: (raw['address'] as String?)?.trim().isNotEmpty == true
              ? raw['address'] as String
              : (fallback?.label ?? ''),
          lat: (raw['lat'] as num?)?.toDouble(),
          lng: (raw['lng'] as num?)?.toDouble(),
        );
      }
      return fallback ?? const ReservationPlace(label: '');
    }

    final id = trip['tripId'] as String;
    final brand = RidePaymentMethod.brandOf(trip) ?? 'cash';
    final fare = Money.fromWire(trip['fare']);
    final category =
        (trip['categoryId'] as String?) ?? draft?.categoryId ?? 'economy';
    final at =
        WireTime.tryParse(trip['scheduledAt']) ??
        draft?.scheduledPickupAt ??
        DateTime.now();
    final driver = trip['driver'];
    final cancellation = trip['cancellation'];
    final actor = cancellation is Map ? cancellation['actor'] : null;
    final cancelFee = cancellation is Map
        ? Money.fromWire(cancellation['fee'])
        : null;
    final stops = trip['stops'];
    return Reservation(
      reservationId: id,
      createdAt: WireTime.tryParse(trip['createdAt']) ?? DateTime.now(),
      scheduledPickupAt: at,
      pickup: place(trip['pickup'], draft?.pickup),
      destination: place(trip['dropoff'], draft?.destination),
      stops: [
        if (stops is List)
          for (final s in stops) place(s, null),
      ],
      categoryId: category,
      categoryName:
          draft?.categoryName ?? categoryLabel?.call(category) ?? category,
      categoryImage: draft?.categoryImage ?? '',
      price: fare == null
          ? (draft?.price ?? 0)
          : fare.amountMinor / Money.minorPerMajor(fare.currency),
      // PROMOTIONS price (0.18.213): the booked trip's own Movera-paid
      // discount fare line (held at booking); the fare stays full.
      moveraDiscountMinor: fare == null
          ? (draft?.moveraDiscountMinor ?? 0)
          : TripDiscount.minorOf(
              trip,
              currency: fare.currency,
              fareMinor: fare.amountMinor,
            ),
      currency: fare?.currency ?? draft?.currency ?? Money.defaultCurrency,
      // The SERVER's method, never the draft's: the draft only names it.
      paymentMethod: draft != null && draft.paymentBrand == brand
          ? draft.paymentMethod
          : cardName?.call(brand) ??
                appMethodName(brand) ??
                RidePaymentMethod.labelOf(brand),
      paymentBrand: brand,
      status: statusOf(trip['status']),
      // v0.18.152 (bookLater.liveFixes.driverShown): a list driver holds
      // the ride; no driver details until he drives to the pickup.
      assignedByServer: trip['driverAssigned'] == true,
      driver: driver is Map
          ? ReservationDriver.tryParse({...driver, 'id': driver['driverId']})
          : null,
      note: draft?.note,
      cancellationActor: switch (actor) {
        'rider' => TripCancellationActor.rider,
        'driver' => TripCancellationActor.driver,
        'admin' => TripCancellationActor.admin,
        'system' => TripCancellationActor.system,
        _ => null,
      },
      cancelledAt: cancellation is Map
          ? WireTime.tryParse(cancellation['at'])
          : null,
      cancellationFee: cancelFee,
      timeZone: draft?.timeZone,
      // v0.18.92 (BQ-M22): the server's cancel preview of the booked ride.
      cancelPreview: CancelPreview.fromWire(
        trip['cancelPreview'],
      )?.onDevice(ServerClock.toDevice),
    );
  }
}
