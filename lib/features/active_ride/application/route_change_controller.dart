import 'dart:convert';

import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/application/wallet_ride_approval.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/promotions/data/trip_discount_refresh.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/fare/domain/fare_rules.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';

export 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart'
    show RideSnapshot;

/// A priced route change the rider has not confirmed yet.
class RouteChangeQuote {
  const RouteChangeQuote({
    required this.pickupAddress,
    required this.pickupPoint,
    required this.destinationAddress,
    required this.destinationPoint,
    required this.stops,
    required this.oldPriceKr,
    required this.newPriceKr,
    this.routeQuoteId,
    this.expiresAt,
    this.newTotalMinor,
    this.differenceMinor,
    this.expectedVersion,
    this.currency = Money.defaultCurrency,
    this.leavesFixedPrice = false,
    this.cardHold,
  });

  /// Fable research M1 (contract.json#cardPayments.holdShown):
  /// `RouteQuote.cardHold.amount`, the EXTRA amount this change would hold
  /// on the ride's card; null when none is needed (or not a card ride).
  final Money? cardHold;

  /// v0.18.9 `RouteQuote.leavesFixedPrice`: the new route ends the trip's
  /// fixed price (`fixedPriceTrips: switch_to_normal`); said before confirm.
  final bool leavesFixedPrice;

  final String pickupAddress;
  final GeoPoint pickupPoint;
  final String destinationAddress;
  final GeoPoint destinationPoint;
  final List<RouteStop> stops;

  /// Whole units of [currency] (the trip's, Q7).
  final double oldPriceKr;
  final double newPriceKr;

  /// ISO-4217 code of every amount of this change.
  final String currency;

  /// ARCH-14 / contract C-7: the server's id for this priced change, when it
  /// sends one. Apply sends it back with the amounts, so the server applies
  /// exactly the price the rider confirmed or refuses (409) and the rider
  /// sees the new price first.
  final String? routeQuoteId;
  final DateTime? expiresAt;
  final int? newTotalMinor;
  final int? differenceMinor;

  /// R-O2: the trip version the price was asked for. Applying sends it, so
  /// a change confirmed on a trip that moved on meanwhile is refused.
  final int? expectedVersion;

  /// Positive when the rider pays more, negative when money comes back.
  ///
  /// rider-u36: the server's `differenceMinor` (what it charges or refunds,
  /// against the trip's fare as the server holds it) wins; the difference
  /// to this device's price is only a fallback for a server that sends none.
  double get differenceKr => differenceMinor != null
      ? Money(differenceMinor!, currency).major
      : newPriceKr - oldPriceKr;

  /// rider-u43: true when the change costs or refunds anything, compared in
  /// minor units. A "below half a unit" rule hid real cent and millime
  /// changes (18.20 € to 18.60 €) as "Same price" in EUR and TND zones.
  bool get changesPrice =>
      (differenceMinor ??
          Money.fromLegacyMajor(differenceKr, currency).amountMinor) !=
      0;

  Map<String, dynamic> toRequest() => {
    'pickupAddress': pickupAddress,
    'pickupLat': pickupPoint.latitude,
    'pickupLng': pickupPoint.longitude,
    'destinationAddress': destinationAddress,
    'destinationLat': destinationPoint.latitude,
    'destinationLng': destinationPoint.longitude,
    'stops': [for (final stop in stops) stop.toJson()],
  };
}

/// Why a route change could not be priced or applied.
enum RouteChangeFailure {
  pickupLocked,
  rideFinished,
  addressNotFound,
  network,
  priceChanged,

  /// R-O2: the trip changed since the rider's screen read it.
  stale,

  /// Q40: after accept the pickup may move only a short way.
  pickupTooFar,

  /// P5-R4: the server does not offer route changes.
  unavailable,

  /// v0.18.9 (G7 decision 5): more stops than the zone's `booking.maxStops`.
  tooManyStops,

  /// v0.18.9: a change already waits for the driver.
  pending,

  /// v0.18.9: a fixed-price trip keeps its route (`fixedPriceTrips: block`).
  fixedRoute,

  /// v0.18.9: the zone allows a change only once the rider is on board
  /// (`routeChange.beforePickup: false`).
  beforePickupOff,

  /// Deep re-check P2-M6: a stop the driver already reached cannot be
  /// removed or moved (`visited_stop_changed`).
  visitedStop,

  /// P2-L1: Movera answered but could not price or apply the change (a
  /// 5xx such as `pricing_invalid`, or a reason this app does not know);
  /// not a network problem.
  refused,

  /// The extra card hold was declined, or the bank's check failed.
  declined,

  /// The bank wants a check and it could not start here.
  bankCheck,

  /// 402 wallet_no_higher_price: an Apple Pay / Google Pay ride without a
  /// saved agreement.
  walletNoHigherPrice,

  /// 429 card_attempts_blocked.
  attemptsBlocked,

  /// 503 payments_unavailable: Stripe cannot be asked, nothing changed.
  cardsDown,

  /// The rider closed the bank's check: the route stays, nothing is said.
  closed,

  /// 400 airport_point_invalid: the picked terminal is not offered any more
  /// (forgotten; the next try goes without it).
  airportPoint,
}

class RouteChangeException implements Exception {
  const RouteChangeException(
    this.failure, {
    this.maxPickupMoveMeters,
    this.maxStops,
    this.walletName,
  });
  final RouteChangeFailure failure;

  /// "Apple Pay" / "Google Pay" for [RouteChangeFailure.walletNoHigherPrice].
  final String? walletName;

  /// The zone's limit behind [RouteChangeFailure.tooManyStops].
  final int? maxStops;

  /// The zone's limit behind [RouteChangeFailure.pickupTooFar] (Q40).
  final int? maxPickupMoveMeters;

  /// The rider's words; empty for [RouteChangeFailure.closed].
  String get message => switch (failure) {
    RouteChangeFailure.pickupLocked => L10n.current.routePickupLocked,
    RouteChangeFailure.rideFinished => L10n.current.routeNoLongerChangeable,
    RouteChangeFailure.addressNotFound => L10n.current.routeAddressNotFound,
    RouteChangeFailure.network => L10n.current.routeUpdateFailed,
    RouteChangeFailure.priceChanged => L10n.current.routePriceChanged,
    RouteChangeFailure.stale => rideJustChangedMessage,
    RouteChangeFailure.unavailable => L10n.current.routeChangeUnavailable,
    RouteChangeFailure.tooManyStops => L10n.current.g7TooManyStops(
      '${maxStops ?? RiderAppConfig.defaultMaxStops}',
    ),
    RouteChangeFailure.pending => L10n.current.g7RouteWaiting,
    RouteChangeFailure.fixedRoute => L10n.current.g7RouteFixedRoute,
    RouteChangeFailure.beforePickupOff => L10n.current.g7RouteBeforePickupOff,
    RouteChangeFailure.visitedStop => L10n.current.routeVisitedStopLocked,
    RouteChangeFailure.refused => L10n.current.routeChangeRefused,
    RouteChangeFailure.declined => L10n.current.paymentSwitchDeclined,
    RouteChangeFailure.bankCheck => L10n.current.paymentSwitchBankCheck,
    RouteChangeFailure.walletNoHigherPrice => L10n.current.walletNoHigherPrice(
      walletName ?? 'Apple Pay',
    ),
    RouteChangeFailure.attemptsBlocked => L10n.current.cardAttemptsBlocked,
    RouteChangeFailure.cardsDown => L10n.current.cardPaymentsDown,
    RouteChangeFailure.closed => '',
    RouteChangeFailure.airportPoint => L10n.current.airportChooseTerminal,
    RouteChangeFailure.pickupTooFar => L10n.current.routePickupTooFar(
      '${maxPickupMoveMeters ?? RiderAppConfig.defaultMaxPickupMoveAfterAcceptMeters}',
    ),
  };
}

/// Changes the route of a ride that is being searched, waited for or driven:
/// prices the new route first, then applies it and tells the driver.
class RouteChangeController {
  RouteChangeController({
    required ApiClient api,
    required GeocodingRepository geocoding,
    RideSession? session,
    bool zoneAllows = false,
    int? maxStops,
    CardActionConfirmer? confirmer,
    WalletRideApproval? walletApproval,
  }) : _api = api,
       _confirmer = confirmer,
       _walletApproval = walletApproval,
       _geocoding = geocoding,
       _session = session,
       _zoneAllows = zoneAllows,
       _maxStops = maxStops;

  /// Contract v0.18.9 (G7 decision 3): the trip zone's `routeChange.on`.
  /// On the contract wire a change is offered only when it is on.
  final bool _zoneAllows;

  /// The zone's `booking.maxStops` (G7 decision 5); null = not checked here
  /// (the server still refuses `too_many_stops`).
  final int? _maxStops;

  final ApiClient _api;

  /// The bank's check (the app's own when null).
  final CardActionConfirmer? _confirmer;

  /// The Apple Pay / Google Pay sheet of a dearer change (the app's own when
  /// null).
  final WalletRideApproval? _walletApproval;
  final GeocodingRepository _geocoding;

  /// R-O2: where the trip's projection version comes from (and goes to).
  /// Without one, requests carry no `expectedVersion`.
  final RideSession? _session;

  /// Whether a booked route can change here. The demo always can. On the
  /// contract wire (v0.18.9, driver group 7) movera-server prices and
  /// applies a change (`/trips/{id}/route-quote`, `PATCH /trips/{id}`), so
  /// it is offered when the trip zone's `routeChange.on` is on; otherwise
  /// the rider is told so before editing anything and no request is sent.
  bool get available => !_api.contractWire || _zoneAllows;

  /// True when this controller speaks the contract (v0.18.9) wire.
  bool get contractWire => _api.contractWire;

  /// v0.18.143: [to] is another pickup than [ride]'s (more than 1 m).
  static bool pickupMoved(RideSnapshot ride, GeoPoint to) =>
      GeoDistance.metersBetween(
        ride.pickupLat,
        ride.pickupLng,
        to.latitude,
        to.longitude,
      ) >
      1;

  /// The ride as last saved on this device, if any.
  static Future<RideSnapshot?> storedRide() => RideSnapshotStore.read();

  /// Prices the new route. Addresses without a point are geocoded first.
  Future<RouteChangeQuote> preview({
    required RideSnapshot ride,
    String? pickupAddress,
    GeoPoint? pickupPoint,
    required String destinationAddress,
    GeoPoint? destinationPoint,
    List<String> stops = const [],
    List<GeoPoint?> stopPoints = const [],
    int? maxPickupMoveMeters,
  }) async {
    if (!available) {
      throw const RouteChangeException(RouteChangeFailure.unavailable);
    }
    final id = ride.rideId;
    if (id == null) {
      throw const RouteChangeException(RouteChangeFailure.network);
    }
    final pickup = pickupAddress?.trim().isNotEmpty == true
        ? pickupAddress!.trim()
        : ride.pickupAddress;
    // rider-u37: a point the rider placed (map pick, suggestion) wins, even
    // when its label is the current address; only a bare label is looked up.
    final pickupAt =
        pickupPoint ??
        (pickup == ride.pickupAddress
            ? GeoPoint(ride.pickupLat, ride.pickupLng)
            : await _locate(pickup));
    // Q40: once a driver has accepted, a pickup further than the limit is a
    // new ride, not a route change.
    if (maxPickupMoveMeters != null &&
        GeoDistance.metersBetween(
              ride.pickupLat,
              ride.pickupLng,
              pickupAt.latitude,
              pickupAt.longitude,
            ) >
            maxPickupMoveMeters) {
      throw RouteChangeException(
        RouteChangeFailure.pickupTooFar,
        maxPickupMoveMeters: maxPickupMoveMeters,
      );
    }
    final destination = destinationAddress.trim();
    final destinationAt =
        destinationPoint ??
        (destination == ride.destinationAddress
            ? GeoPoint(ride.destinationLat, ride.destinationLng)
            : await _locate(destination));
    final located = <RouteStop>[];
    for (var i = 0; i < stops.length; i++) {
      final address = stops[i].trim();
      if (address.isEmpty) continue;
      final known = ride.stops.where((s) => s.address == address).firstOrNull;
      final point =
          (i < stopPoints.length ? stopPoints[i] : null) ??
          (known == null ? null : GeoPoint(known.latitude, known.longitude)) ??
          await _locate(address);
      located.add(
        RouteStop(
          address: address,
          latitude: point.latitude,
          longitude: point.longitude,
        ),
      );
    }
    final max = _maxStops;
    if (max != null && located.length > max) {
      throw RouteChangeException(
        RouteChangeFailure.tooManyStops,
        maxStops: max,
      );
    }
    if (_api.contractWire) {
      return _contractQuote(
        ride: ride,
        id: id,
        // v0.18.143 (whileSearching): a moved pickup goes with the price;
        // the server takes it only while the ride is searched.
        pickup: pickupMoved(ride, pickupAt) ? (pickup, pickupAt) : null,
        destination: destination,
        destinationAt: destinationAt,
        stops: located,
      );
    }
    final draft = RouteChangeQuote(
      pickupAddress: pickup,
      pickupPoint: pickupAt,
      destinationAddress: destination,
      destinationPoint: destinationAt,
      stops: located,
      oldPriceKr: ride.price,
      newPriceKr: ride.price,
      currency: ride.currency,
    );
    final version = _session?.projectionVersionOf(id);
    final response = await _send(
      () => _api.post(
        '/api/v1/rides/$id/route-quote',
        body: {...draft.toRequest(), 'expectedVersion': ?version},
      ),
    );
    final price = _newPrice(response, ride.currency);
    final quoteId = response['routeQuoteId'];
    return RouteChangeQuote(
      pickupAddress: draft.pickupAddress,
      pickupPoint: draft.pickupPoint,
      destinationAddress: draft.destinationAddress,
      destinationPoint: draft.destinationPoint,
      stops: draft.stops,
      oldPriceKr: ride.price,
      newPriceKr: price?.major ?? ride.price,
      routeQuoteId: quoteId is String && quoteId.trim().isNotEmpty
          ? quoteId.trim()
          : null,
      expiresAt: WireTime.tryParse(response['expiresAt']),
      newTotalMinor: price?.amountMinor,
      differenceMinor:
          (Money.fromWire(response['difference']) ??
                  Money.tryMinor(
                    response['differenceMinor'],
                    response['currency'] ?? ride.currency,
                  ))
              ?.amountMinor,
      expectedVersion: version,
      currency: ride.currency,
    );
  }

  /// v0.18.9 `POST /trips/{id}/route-quote { expectedVersion, dropoff,
  /// stops }` → `RouteQuote { routeQuoteId, total, difference, expiresAt }`.
  /// The pickup stays (the server prices from where the trip is).
  Future<RouteChangeQuote> _contractQuote({
    required RideSnapshot ride,
    required String id,
    (String, GeoPoint)? pickup,
    required String destination,
    required GeoPoint destinationAt,
    required List<RouteStop> stops,
  }) async {
    final version = _session?.projectionVersionOf(id);
    // As at a booking: a picked airport terminal is named.
    Map<String, dynamic> place(GeoPoint at, String address) =>
        ApiQuoteRepository.contractPlace(at.latitude, at.longitude, address);
    final from = pickup == null ? null : place(pickup.$2, pickup.$1);
    final to = place(destinationAt, destination);
    final via = [
      for (final stop in stops)
        place(GeoPoint(stop.latitude, stop.longitude), stop.address),
    ];
    final response = await _send(() async {
      try {
        return await _api.post(
          '/api/v1/trips/${Uri.encodeComponent(id)}/route-quote',
          body: {
            'expectedVersion': ?version,
            'pickup': ?from,
            'dropoff': to,
            'stops': via,
          },
        );
      } on ApiError catch (error) {
        if (isAirportPointGoneError(error)) {
          AirportPlaceMemory.forgetIn([from, to, ...via]);
        }
        rethrow;
      }
    });
    final total = Money.fromWire(response['total']);
    final price = total != null && total.currency == ride.currency
        ? total
        : null;
    final quoteId = response['routeQuoteId'];
    return RouteChangeQuote(
      pickupAddress: pickup?.$1 ?? ride.pickupAddress,
      pickupPoint: pickup?.$2 ?? GeoPoint(ride.pickupLat, ride.pickupLng),
      destinationAddress: destination,
      destinationPoint: destinationAt,
      stops: stops,
      oldPriceKr: ride.price,
      newPriceKr: price?.major ?? ride.price,
      routeQuoteId: quoteId is String && quoteId.trim().isNotEmpty
          ? quoteId.trim()
          : null,
      expiresAt: WireTime.tryParse(response['expiresAt']),
      newTotalMinor: price?.amountMinor,
      differenceMinor: Money.fromWire(response['difference'])?.amountMinor,
      expectedVersion: version,
      currency: ride.currency,
      leavesFixedPrice: response['leavesFixedPrice'] == true,
      cardHold: CardHold.fromWire(
        response['cardHold'],
        currency: ride.currency,
      ),
    );
  }

  /// A repeat after the bank's check or the wallet's sheet whose answer was
  /// lost: the next try of the same quote is that same request (same body, same key). In memory
  /// only: nothing is kept over a restart.
  ({String quoteId, String? intentId, String? approved, int? version})? _kept;

  /// [call], once more when its answer was lost.
  static Future<T> _onceMoreIfLost<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (error) {
      if (error is ApiError &&
          (!error.isRetryable || error.detail == 'card_attempts_blocked')) {
        rethrow;
      }
      return call();
    }
  }

  /// v0.18.9 `PATCH /trips/{id} { expectedVersion, routeQuoteId }`: the
  /// driver is asked; the route changes only once they accept (or at once
  /// when the zone lets no driver refuse). Returns the projection's
  /// `routeChange` (pending, or accepted by the system).
  Future<TripRouteChange?> propose({
    required RideSnapshot ride,
    required RouteChangeQuote quote,
  }) async {
    final id = ride.rideId;
    final quoteId = quote.routeQuoteId;
    if (id == null || quoteId == null) {
      throw const RouteChangeException(RouteChangeFailure.network);
    }
    final kept = _kept?.quoteId == quoteId ? _kept : null;
    final version = kept == null
        ? _session?.projectionVersionOf(id) ?? quote.expectedVersion
        : kept.version;
    // An Apple Pay / Google Pay ride: the rider approves the new total in
    // the sheet when more must be held.
    final wallet = WalletApprovedSend(
      brand: ride.paymentMethodId ?? ride.paymentMethod,
      total: quote.newTotalMinor == null
          ? Money.fromLegacyMajor(quote.newPriceKr, quote.currency)
          : Money(quote.newTotalMinor!, quote.currency),
      pickupLat: ride.pickupLat,
      pickupLng: ride.pickupLng,
      approval: _walletApproval,
      approved: kept?.approved,
    );
    Future<Map<String, dynamic>> patch([String? checked]) => _api.patch(
      '/api/v1/trips/${Uri.encodeComponent(id)}',
      body: {
        'expectedVersion': ?version,
        'routeQuoteId': quoteId,
        // contract.json#cardPayments.routeChangeHold: the checked hold.
        'paymentIntentId': ?checked,
        // contract.json#cardPayments.walletRiderApproval.
        'walletPaymentMethodId': ?wallet.approved,
      },
      // Another body is another request, with its own key.
      idempotencyKey: switch ((checked, wallet.approved)) {
        (null, null) => stableIdempotencyKey('route-change', quoteId),
        (final id?, null) => stableIdempotencyKey(
          'route-change-checked',
          '$quoteId:$id',
        ),
        (final id, final pm?) => stableIdempotencyKey(
          'route-change-approved',
          '$quoteId:$pm:${id ?? ''}',
        ),
      },
    );
    Future<Map<String, dynamic>> repeat(String? checked) async {
      _kept = (
        quoteId: quoteId,
        intentId: checked,
        approved: wallet.approved,
        version: version,
      );
      try {
        final answer = await _onceMoreIfLost(() => patch(checked));
        _kept = null;
        return answer;
      } on ApiError catch (error) {
        // Answered: the hold is refused or not wanted any more.
        if (!error.isRetryable) _kept = null;
        rethrow;
      }
    }

    // A dearer ride paid by card needs an extra hold: the bank's check
    // opens once, then the change goes again.
    final sent = await _send(
      () => CardCheckedSend(_confirmer ?? StripeCardActionConfirmer(api: _api))
          .send(
            kept == null
                ? () => wallet.send(
                    () => wallet.approved == null ? patch() : repeat(null),
                  )
                : () => repeat(kept.intentId),
            repeat: repeat,
          ),
      paidWith: ride.paymentMethodId ?? ride.paymentMethod,
    );
    final response = switch (sent) {
      CardSendDone(:final value) => value,
      CardSendRefused() => throw const RouteChangeException(
        RouteChangeFailure.declined,
      ),
      CardSendClosed() => throw const RouteChangeException(
        RouteChangeFailure.closed,
      ),
      CardSendCouldNotStart() => throw const RouteChangeException(
        RouteChangeFailure.bankCheck,
      ),
      CardSendBlocked() => throw const RouteChangeException(
        RouteChangeFailure.attemptsBlocked,
      ),
    };
    _session?.observeProjection(response);
    return TripRouteChange.fromWire(response['routeChange']);
  }

  /// v0.18.9 `POST /trips/{id}/route-change/withdraw { expectedVersion,
  /// changeId }`: the rider takes a pending change back.
  Future<TripRouteChange?> withdraw({
    required String tripId,
    required String changeId,
  }) async {
    final version = _session?.projectionVersionOf(tripId);
    final response = await _send(
      () => _api.post(
        '/api/v1/trips/${Uri.encodeComponent(tripId)}/route-change/withdraw',
        body: {'expectedVersion': ?version, 'changeId': changeId},
      ),
    );
    _session?.observeProjection(response);
    return TripRouteChange.fromWire(response['routeChange']);
  }

  /// v0.18.143 (whileSearching.smallMove): the saved ride after the
  /// same-price pickup move ([address] at [point]).
  static Future<RideSnapshot> adoptMovedPickup(
    RideSnapshot ride,
    String address,
    GeoPoint point,
  ) async {
    final updated = ride.copyWith(
      savedAt: DateTime.now(),
      pickupAddress: address,
      pickupLat: point.latitude,
      pickupLng: point.longitude,
    );
    await RideSnapshotStore.save(updated);
    return updated;
  }

  /// The saved ride once the driver accepted [change]: its drop-off, stops
  /// and new total.
  ///
  /// PROMOTIONS price (0.18.213): a trip that showed a Movera discount is
  /// read again at once ([TripDiscountRefresh]): the new price is shown
  /// with the fresh trip's own discount line, or in full when it has none.
  static Future<RideSnapshot> adoptAccepted(
    RideSnapshot ride,
    TripRouteChange change, {
    ApiClient? api,
  }) async {
    final drop = change.dropoff;
    final total = change.total;
    final newPrice = total != null && total.currency == ride.currency
        ? total.major
        : ride.price;
    final discountMinor = await TripDiscountRefresh.after(
      lastMinor: ride.moveraDiscountMinor,
      tripId: ride.rideId,
      currency: ride.currency,
      fareMajor: newPrice,
      api: api,
    );
    // v0.18.143 (whileSearching): a change made while searching moves the
    // pickup too.
    final pickup = change.pickup;
    final updated = ride.copyWith(
      savedAt: DateTime.now(),
      pickupAddress: pickup?.address ?? ride.pickupAddress,
      pickupLat: pickup?.lat ?? ride.pickupLat,
      pickupLng: pickup?.lng ?? ride.pickupLng,
      destinationAddress: drop?.address ?? ride.destinationAddress,
      destinationLat: drop?.lat ?? ride.destinationLat,
      destinationLng: drop?.lng ?? ride.destinationLng,
      stops: [
        for (final stop in change.stops)
          RouteStop(
            address: stop.address ?? '',
            latitude: stop.lat,
            longitude: stop.lng,
          ),
      ],
      price: newPrice,
      moveraDiscountMinor: discountMinor,
    );
    await RideSnapshotStore.save(updated);
    return updated;
  }

  /// Applies a previewed change and returns the updated, saved snapshot.
  Future<RideSnapshot> apply({
    required RideSnapshot ride,
    required RouteChangeQuote quote,
    Object? refundTo,
  }) async {
    final id = ride.rideId;
    if (id == null) {
      throw const RouteChangeException(RouteChangeFailure.network);
    }
    final refund = refundTo?.toString().split('.').last;
    final body = <String, dynamic>{
      ...quote.toRequest(),
      'routeChange': true,
      // ARCH-14: the change and the price the rider confirmed, together.
      if (quote.routeQuoteId != null) 'routeQuoteId': quote.routeQuoteId,
      'expectedTotalMinor':
          quote.newTotalMinor ??
          Money.fromLegacyMajor(quote.newPriceKr, quote.currency).amountMinor,
      if (quote.differenceMinor != null)
        'expectedDifferenceMinor': quote.differenceMinor,
      // ARCH-9: the method by id. The label stays until the backend
      // contract is agreed.
      if (ride.paymentMethodId != null) 'paymentMethodId': ride.paymentMethodId,
      'paymentMethod': ride.paymentMethod,
      if (refund != null) 'refundTo': refund,
    };
    // ARCH-4: one key per confirmed change, the same on every send of it
    // (a retry after a timeout, a new controller, a reload), so the server
    // never charges or refunds the difference twice.
    final key = stableIdempotencyKey(
      'route-change',
      jsonEncode({'rideId': id, 'version': ride.version, ...body}),
    );
    // R-O2: the version the price was asked for, kept out of the key so a
    // resend of the same confirmed change is the same request.
    final expectedVersion = quote.expectedVersion;
    Future<Map<String, dynamic>> patch() => _api.patch(
      '/api/v1/rides/$id',
      body: {...body, 'expectedVersion': ?expectedVersion},
      idempotencyKey: key,
    );
    final response = await _send(() async {
      try {
        return await patch();
      } catch (error) {
        // rider-u38: a timeout or dropped connection says nothing about
        // whether the server applied the change. The same request again
        // (same key) gets the server's answer, so a change it already
        // applied is adopted instead of being reported as failed.
        if (error is ApiError && !error.isRetryable) rethrow;
        return await patch();
      }
    });
    _session?.observeProjection(response);
    final newPrice =
        _newPrice(response, ride.currency)?.major ?? quote.newPriceKr;
    final serverRide = response['ride'];
    final serverMax = serverRide is Map ? serverRide['maxOfferMinor'] : null;
    // PROMOTIONS price (0.18.213): the changed trip's own Movera discount,
    // from the answer's fare lines or the trip read again at once; none
    // when the fresh trip has no discount line (never an old one).
    final discountMinor = await TripDiscountRefresh.after(
      lastMinor: ride.moveraDiscountMinor,
      tripId: id,
      currency: ride.currency,
      fareMajor: newPrice,
      answer: serverRide is Map ? serverRide : null,
      api: _api,
    );
    final updated = ride.copyWith(
      savedAt: DateTime.now(),
      pickupAddress: quote.pickupAddress,
      pickupLat: quote.pickupPoint.latitude,
      pickupLng: quote.pickupPoint.longitude,
      destinationAddress: quote.destinationAddress,
      destinationLat: quote.destinationPoint.latitude,
      destinationLng: quote.destinationPoint.longitude,
      stops: quote.stops,
      price: newPrice,
      moveraDiscountMinor: discountMinor,
      // ARCH-20: a new route has a new offer ceiling.
      maxOfferMinor: serverMax is num && serverMax > 0
          ? serverMax.round()
          : ride.maxOfferMinor == null
          ? null
          : Money.fromLegacyMajor(
              FareRules.maximum(newPrice),
              ride.currency,
            ).amountMinor,
    );
    await RideSnapshotStore.save(updated);
    return updated;
  }

  /// ARCH-11: the new total in minor units wins; the legacy whole-unit
  /// field is read only when the server sends nothing else. A total in
  /// another currency than the trip's ([currency]) is not its price.
  static Money? _newPrice(Map<String, dynamic> response, String currency) {
    final price =
        Money.fromWire(response['newTotal']) ??
        Money.tryMinor(
          response['newTotalMinor'],
          response['currency'] ?? currency,
        ) ??
        Money.tryLegacyMajor(response['newPriceKr'], currency);
    return price != null && price.currency == currency ? price : null;
  }

  Future<GeoPoint> _locate(String address) async {
    final PlaceResult? found;
    try {
      found = await _geocoding.forward(address);
    } catch (_) {
      throw const RouteChangeException(RouteChangeFailure.network);
    }
    if (found == null) {
      throw const RouteChangeException(RouteChangeFailure.addressNotFound);
    }
    return found.point;
  }

  /// [paidWith]: the ride's method, for a refusal that names it.
  Future<T> _send<T>(Future<T> Function() call, {String? paidWith}) async {
    try {
      return await call();
    } on ApiError catch (error) {
      _session?.observeProjection(error.projection);
      if (error.isVersionMismatch) {
        throw const RouteChangeException(RouteChangeFailure.stale);
      }
      if (error.detail == 'wallet_no_higher_price') {
        throw RouteChangeException(
          RouteChangeFailure.walletNoHigherPrice,
          walletName: walletNameOf(paidWith),
        );
      }
      // R-O4: the lower-case reason beside the contract code, else the
      // contract code itself.
      if (error.detail == 'too_many_stops') {
        final max = (error.details ?? const <String>[])
            .map((d) => RegExp(r'^maxStops=(\d+)$').firstMatch(d))
            .whereType<RegExpMatch>()
            .map((m) => int.parse(m.group(1)!))
            .firstOrNull;
        throw RouteChangeException(
          RouteChangeFailure.tooManyStops,
          maxStops: max ?? _maxStops,
        );
      }
      throw RouteChangeException(switch (error.detail) {
        'airport_point_invalid' => RouteChangeFailure.airportPoint,
        'pickup_locked' => RouteChangeFailure.pickupLocked,
        'pickup_too_far' => RouteChangeFailure.pickupTooFar,
        'ride_finished' ||
        'invalid_transition' => RouteChangeFailure.rideFinished,
        'route_change_pending' => RouteChangeFailure.pending,
        'route_change_off' => RouteChangeFailure.unavailable,
        'payments_unavailable' => RouteChangeFailure.cardsDown,
        'route_change_fixed_route' => RouteChangeFailure.fixedRoute,
        'route_change_before_pickup_off' => RouteChangeFailure.beforePickupOff,
        'visited_stop_changed' => RouteChangeFailure.visitedStop,
        'route_change_not_pending' => RouteChangeFailure.rideFinished,
        'route_quote_used' ||
        'route_quote_expired' ||
        'route_quote_not_found' ||
        'route_quote_mismatch' ||
        'route_quote_price_changed' ||
        'conflict' => RouteChangeFailure.priceChanged,
        // A server answer is never "check your connection" (P2-L1).
        _ =>
          (error.statusCode ?? 0) > 0 &&
                  error.code != 'NETWORK' &&
                  error.code != 'TIMEOUT'
              ? RouteChangeFailure.refused
              : RouteChangeFailure.network,
      });
    } on WalletApprovalClosed {
      throw const RouteChangeException(RouteChangeFailure.closed);
    } catch (_) {
      throw const RouteChangeException(RouteChangeFailure.network);
    }
  }
}
