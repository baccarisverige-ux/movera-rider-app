import 'dart:async';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'dart:convert';

import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/quoted_route.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';

class ApiQuoteRepository implements QuoteRepository {
  ApiQuoteRepository({required this.api, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ApiClient api;
  final DateTime Function() _clock;
  bool lastUsedFallback = false;

  /// How long one `POST /quotes` answer (a quote per category of the zone)
  /// serves the other categories of the same route. Select Ride asks per
  /// category in small batches; within this window they share one request.
  static const batchReuse = Duration(seconds: 20);

  final Map<String, _QuoteBatch> _batches = {};

  /// The places each contract quote was priced for, by quoteId. A contract
  /// trip must name exactly the quoted pickup, dropoff and stops (server
  /// `quote_mismatch` otherwise), so booking sends these.
  static final Map<String, QuotedRoute> _routes = {};

  /// Contract quotes already booked: the server takes a quote once
  /// (`quote_used`), so a batch holding one is not reused.
  static final Set<String> _booked = {};

  /// The route [quoteId] was priced for, when this app asked for it.
  static QuotedRoute? routeOf(String? quoteId) =>
      quoteId == null ? null : _routes[quoteId];

  /// PICKUP-CIRCLE-300 (contract.json#pickupLock.circle.booking): the pin
  /// rests inside [quoteId]'s circle, so the trip books that quote with the
  /// pin as its pickup (the server checks the circle and the price area).
  static void movePickupWithinCircle(
    String quoteId,
    double lat,
    double lng,
    String? address,
  ) {
    final route = _routes[quoteId];
    if (route == null) return;
    _routes[quoteId] = QuotedRoute(
      pickup: contractPlace(lat, lng, address),
      dropoff: route.dropoff,
      stops: route.stops,
      expiresAt: route.expiresAt,
    );
  }

  /// [quoteId] went into a trip; it is never offered again.
  static void markBooked(String quoteId) {
    _booked.add(quoteId);
    _routes.remove(quoteId);
  }

  /// Contract v0.18.17 Book later: while Select Ride prices a ride for
  /// later, its pickup instant (null: a ride now). Set by the screen's
  /// controller before it asks for prices.
  DateTime? scheduledAt;

  /// The contract `PaymentMethod` the price is asked for (`QuoteRequest
  /// .paymentMethod`): a discount may be for some methods only, so the
  /// server prices the method the ride is booked with. Null: none chosen,
  /// the field is left out. Set as [scheduledAt], before each question.
  String? paymentMethod;

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async {
    lastUsedFallback = false;
    if (api.contractWire) {
      return _contractQuote(
        rideType: rideType,
        pickup: pickup,
        destination: destination,
        pickupPoint: pickupPoint,
        destinationPoint: destinationPoint,
        stops: stops,
      );
    }
    try {
      final json = await api.post(
        '/api/v1/quotes',
        body: {
          'rideType': rideType,
          'distanceMeters': distanceMeters,
          // v0.18.163: no placeholder 600 s; only a real duration is sent.
          if (durationSeconds != null) 'durationSeconds': durationSeconds,
          'pickup': pickup,
          'destination': destination,
          // ARCH-8 / contract C-2: the points the server routes and prices.
          // The fields above stay until the backend contract is agreed.
          if (pickupPoint != null) ...{
            'pickupLat': pickupPoint.latitude,
            'pickupLng': pickupPoint.longitude,
          },
          if (destinationPoint != null) ...{
            'destinationLat': destinationPoint.latitude,
            'destinationLng': destinationPoint.longitude,
          },
          if (stops.isNotEmpty)
            'stops': [for (final stop in stops) stop.toJson()],
          'apiVersion': 'v1',
        },
      );
      final raw = json['quote'];
      if (raw is! Map) {
        throw const FormatException('malformed quote');
      }
      final map = Map<String, dynamic>.from(raw);
      // ARCH-11 / contract C-0: integer minor units and an ISO-4217 code,
      // either as a `total` Money object or as `totalMinor` + `currency`.
      final total =
          Money.fromWire(map['total']) ??
          Money.tryMinor(
            map['totalMinor'] ?? map['amountMinor'],
            map['currency'] ?? Money.defaultCurrency,
          );
      if (total == null) throw const FormatException('malformed quote');
      final rawId = map['quoteId'] ?? map['id'];
      if (rawId is! String || rawId.trim().isEmpty) {
        throw const FormatException('quote id missing');
      }
      final signedPayload = map['signedPayload'];
      if (signedPayload is! String || signedPayload.trim().isEmpty) {
        throw const FormatException('quote signature missing');
      }
      final expires = WireTime.tryParse(map['expiresAt']);
      if (expires == null) throw const FormatException('quote expiry missing');
      final quote = RideQuote(
        id: rawId.trim(),
        rideType: (map['rideType'] ?? rideType).toString(),
        totalMinor: total.amountMinor,
        currency: total.currency,
        expiresAt: expires,
        baseMinor:
            (map['breakdown'] is Map
                    ? (map['breakdown']['baseMinor'] as num?)
                    : null)
                ?.round() ??
            total.amountMinor,
        distanceMinor:
            (map['breakdown'] is Map
                    ? (map['breakdown']['distanceMinor'] as num?)
                    : null)
                ?.round() ??
            0,
        timeMinor:
            (map['breakdown'] is Map
                    ? (map['breakdown']['timeMinor'] as num?)
                    : null)
                ?.round() ??
            0,
        bookingFeeMinor:
            (map['breakdown'] is Map
                    ? (map['breakdown']['bookingFeeMinor'] as num?)
                    : null)
                ?.round() ??
            0,
        discountMinor:
            (map['breakdown'] is Map
                    ? (map['breakdown']['discountMinor'] as num?)
                    : null)
                ?.round() ??
            0,
        signedPayload: signedPayload.trim(),
        // route-eta-2026-12-01: the server's trip and pickup times.
        tripSeconds: switch (map['tripSeconds']) {
          final num s when s.isFinite && s >= 0 => s.round(),
          _ => null,
        },
        pickupEtaSeconds: switch (map['pickupEtaSeconds']) {
          final num s when s.isFinite && s >= 0 => s.round(),
          _ => null,
        }, // v0.18.200 (contract.json#busyCategory): busy / available.
        availability: QuoteAvailability.fromWire(map['availability']),
      );
      if (quote.expired) throw StateError('expired quote');
      return quote;
    } catch (error, stack) {
      lastUsedFallback = false;
      AppLog.error(
        'quote.unavailable',
        extra: {'rideType': rideType, 'reason': error.toString()},
      );
      AppLog.error(
        'quote.unavailable.stack',
        extra: {'stack': stack.toString()},
      );
      rethrow;
    }
  }

  /// Contract `POST /quotes` (openapi `QuoteRequest` → `QuoteList`): the
  /// route as Places, every category of the pickup's zone in one answer.
  /// A category the zone does not offer has no quote: it is unavailable.
  Future<RideQuote> _contractQuote({
    required String rideType,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async {
    try {
      if (pickupPoint == null || destinationPoint == null) {
        throw const FormatException('a quote needs the pickup and dropoff');
      }
      final at = scheduledAt;
      final body = <String, dynamic>{
        // Contract v0.18.17: Book later is priced as a booked ride (its
        // reservation fee, its window), the price the server books at.
        if (at != null) ...{
          'kind': 'scheduled',
          'scheduledAt': WireTime.format(at),
        },
        'pickup': contractPlace(
          pickupPoint.latitude,
          pickupPoint.longitude,
          pickup,
        ),
        'dropoff': contractPlace(
          destinationPoint.latitude,
          destinationPoint.longitude,
          destination,
        ),
        'stops': [
          for (final stop in stops)
            contractPlace(stop.latitude, stop.longitude, stop.address),
        ],
        'paymentMethod': ?paymentMethod,
      };
      final key = jsonEncode(body);
      final category = CategoryIds.canonical(rideType);
      for (var attempt = 0; attempt < 2; attempt++) {
        final batch = _batchFor(key, body);
        final Map<String, RideQuote> quotes;
        try {
          quotes = await batch.quotes;
        } catch (error) {
          if (identical(_batches[key], batch)) {
            _batches.remove(key);
            // Once per request (the categories of a round share it).
            if (isAirportPointGoneError(error)) {
              AirportPlaceMemory.forgetIn([
                body['pickup'],
                body['dropoff'],
                ...body['stops'] as List,
              ]);
            }
          }
          rethrow;
        }
        final found = quotes[category];
        if (found == null) throw QuoteCategoryNotOffered(category);
        if (_booked.contains(found.id) || found.expired) {
          // Spent or stale: ask the server once more for this route.
          if (identical(_batches[key], batch)) _batches.remove(key);
          continue;
        }
        return RideQuote(
          id: found.id,
          rideType: rideType,
          totalMinor: found.totalMinor,
          currency: found.currency,
          expiresAt: found.expiresAt,
          baseMinor: found.baseMinor,
          distanceMinor: found.distanceMinor,
          timeMinor: found.timeMinor,
          bookingFeeMinor: found.bookingFeeMinor,
          surgeMinor: found.surgeMinor,
          discountMinor: found.discountMinor,
          // Live 5+5 run 2: without it Choose ride saw 0 and showed no
          // « +35 kr obetald avgift » line under a price that held it.
          outstandingFeeMinor: found.outstandingFeeMinor,
          // J10 (v0.18.84): the debt line under the price, never in it.
          walletDebt: found.walletDebt,
          // P3 (v0.18.228 Quote.cardDebt): travels too.
          cardDebt: found.cardDebt,
          // v0.18.163 (contract.json#liveTraffic.rider): the trip time.
          tripSeconds: found.tripSeconds,
          // Plan your ride step 5a: the road distance travels too.
          tripMeters: found.tripMeters,
          routePolyline: found.routePolyline,
          // PROMOTIONS a4: the one applied discount travels too.
          appliedDiscount: found.appliedDiscount,
          // route-eta-2026-12-01: the server's pickup time travels too.
          pickupEtaSeconds: found.pickupEtaSeconds,
          availability: found.availability,
          pickupLockMeters: found.pickupLockMeters,
          // Fable research M1: the card hold travels too.
          cardHold: found.cardHold,
          serverHeld: true,
        );
      }
      throw StateError('no fresh quote for $category');
    } catch (error, stack) {
      AppLog.error(
        'quote.unavailable',
        extra: {'rideType': rideType, 'reason': error.toString()},
      );
      AppLog.error(
        'quote.unavailable.stack',
        extra: {'stack': stack.toString()},
      );
      rethrow;
    }
  }

  /// R2: the next price is asked from the server, never taken from an
  /// answer of the last [batchReuse] (the server did not book at it).
  void forgetAnswers() => _batches.clear();

  /// v0.18.169 (contract.json#riderTripRouteLine): sign-out forgets the
  /// quote batches of this repository and the places every quote was
  /// priced for, and a request still on its way keeps none of them.
  void forgetAll() {
    _batches.clear();
    forgetPricedRoutes();
  }

  /// The places every quote was priced for (all repositories share them).
  static void forgetPricedRoutes() {
    _generation += 1;
    _routes.clear();
  }

  /// Bumped by [forgetPricedRoutes]; an answer of an older one keeps no
  /// priced places.
  static int _generation = 0;

  _QuoteBatch _batchFor(String key, Map<String, dynamic> body) {
    final now = _clock();
    _batches.removeWhere((_, batch) => now.difference(batch.at) > batchReuse);
    return _batches[key] ??= _QuoteBatch(now, _fetchBatch(body));
  }

  Future<Map<String, RideQuote>> _fetchBatch(Map<String, dynamic> body) async {
    // v0.18.169 (SHOULD): taken before the request, so an older answer
    // that lands after a newer one never brings its line back.
    final ticket = QuotedRoutes.nextTicket();
    final generation = _generation;
    final json = await api.post(
      '/api/v1/quotes',
      body: body,
      // contract.json#headers: every mutation names its own key.
      idempotencyKey: newIdempotencyKey('quote'),
    );
    final raw = json['quotes'];
    if (raw is! List) throw const FormatException('malformed quote list');
    final quotes = <String, RideQuote>{};
    final warning = SamePointWarning.fromQuoteList(json['warnings']);
    // v0.18.169: an answer to a request sent before sign-out keeps
    // nothing for the next rider.
    final keep = generation == _generation;
    // Routes of quotes that ran out are of no use to a booking any more.
    final now = DateTime.now();
    _routes.removeWhere((_, route) => route.expiresAt.isBefore(now));
    final waypoints = _tripWaypoints(body);
    var googleLine = false;
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final quote = contractQuoteOf(map, samePointWarning: warning);
      if (quote == null) continue;
      quotes[quote.rideType] = quote;
      // v0.18.167: the booking maps of this trip draw the priced Google line.
      if (quote.routePolyline case final line?) {
        if (QuotedRoutes.remember(waypoints, line, ticket: ticket)) {
          googleLine = true;
        }
      }
      if (!keep) continue;
      _routes[quote.id] = QuotedRoute(
        expiresAt: quote.expiresAt.add(const Duration(minutes: 1)),
        pickup:
            _placeOf(map['pickup']) ?? body['pickup'] as Map<String, dynamic>,
        dropoff:
            _placeOf(map['dropoff']) ?? body['dropoff'] as Map<String, dynamic>,
        stops: map['stops'] is List
            ? [
                for (final stop in map['stops'] as List)
                  if (_placeOf(stop) case final place?) place,
              ]
            : List<Map<String, dynamic>>.from(body['stops'] as List),
      );
    }
    // Follow-up 2026-11-26: a re-quote priced as an estimate (no Google
    // line) must not keep drawing an older Google line of the same trip.
    // v0.18.169: a line that does not decode is dropped the same way.
    if (!googleLine) QuotedRoutes.forget(waypoints, ticket: ticket);
    if (keep) _rememberRoad(body, quotes.values);
    return quotes;
  }

  /// Plan your ride step 5c: a trip with no stops keeps the road metres it
  /// was priced on, per drop-off address. Write only; Choose your ride
  /// never reads it.
  static void _rememberRoad(
    Map<String, dynamic> body,
    Iterable<RideQuote> quotes,
  ) {
    final stops = body['stops'];
    if (stops is List && stops.isNotEmpty) return;
    final road = quotes
        .map((q) => q.tripMeters ?? 0)
        .firstWhere((m) => m > 0, orElse: () => 0);
    final (pickup, dropoff) = (body['pickup'], body['dropoff']);
    if (road <= 0 || pickup is! Map || dropoff is! Map) return;
    final address = dropoff['address'];
    GeoPoint? at(Map place) => place['lat'] is num && place['lng'] is num
        ? GeoPoint(
            (place['lat'] as num).toDouble(),
            (place['lng'] as num).toDouble(),
          )
        : null;
    final (from, to) = (at(pickup), at(dropoff));
    if (address is! String || from == null || to == null) return;
    unawaited(
      PlaceRoadRatioStore.shared.record(
        address: address,
        from: from,
        to: to,
        roadMeters: road,
      ),
    );
  }

  /// A contract `Quote` as a [RideQuote] keyed by its canonical category,
  /// or null when a required field is missing or malformed.
  static RideQuote? contractQuoteOf(
    Map<String, dynamic> map, {
    SamePointWarning? samePointWarning,
  }) {
    final id = map['quoteId'];
    final category = CategoryIds.tryCanonical(map['categoryId']);
    final total = Money.fromWire(map['total']);
    final expires = WireTime.tryParse(map['expiresAt']);
    if (id is! String ||
        id.trim().isEmpty ||
        category == null ||
        total == null ||
        expires == null) {
      return null;
    }
    int line(Set<String> codes) {
      var sum = 0;
      final lines = map['fareLines'];
      if (lines is! List) return 0;
      for (final item in lines) {
        if (item is! Map || !codes.contains(item['code'])) continue;
        final amount = Money.fromWire(item['amount']);
        if (amount != null && amount.currency == total.currency) {
          sum += amount.amountMinor;
        }
      }
      return sum;
    }

    return RideQuote(
      id: id.trim(),
      rideType: category,
      totalMinor: total.amountMinor,
      currency: total.currency,
      expiresAt: expires,
      baseMinor: line(const {'base', 'fixed_route'}),
      distanceMinor: line(const {'distance'}),
      timeMinor: line(const {'time'}),
      bookingFeeMinor: line(const {'app_fee', 'pickup_fee', 'reservation_fee'}),
      surgeMinor: line(const {'surge'}),
      // A discount line is negative on the wire; the app keeps it positive.
      discountMinor: -line(const {'discount'}),
      outstandingFeeMinor: line(const {'outstanding_fee'}),
      // PROMOTIONS a4 (0.18.213 draft): one discount, in the quote's currency.
      appliedDiscount: switch (AppliedDiscount.fromWire(
        map['appliedDiscount'],
      )) {
        final d? when d.amount.currency == total.currency => d,
        _ => null,
      },
      walletDebt: switch (Money.fromWire(map['walletDebt'])) {
        // J10 (v0.18.84 `debtModel.quoteInfo`): in the quote's currency
        // and above 0, as the server sends it; anything else shows none.
        final debt? when debt.currency == total.currency && debt.isPositive =>
          debt,
        _ => null,
      },
      // P3 (v0.18.228 `Quote.cardDebt`, debtWallet.nextRide): in the
      // quote's currency and above 0; anything else shows none.
      cardDebt: switch (Money.fromWire(map['cardDebt'])) {
        final debt? when debt.currency == total.currency && debt.isPositive =>
          debt,
        _ => null,
      },
      // Fable research M1 (contract.json#cardPayments.holdShown): the
      // card hold, in the quote's currency; absent when card is off.
      cardHold: CardHold.fromWire(map['cardHold'], currency: total.currency),
      serverHeld: true,
      pickupAt: WireTime.tryParse(map['pickupAt']),
      samePointWarning: samePointWarning,
      // v0.18.163 (contract.json#liveTraffic.quote): the drive time this
      // price used (live traffic); absent from an older server.
      tripSeconds: switch (map['tripSeconds']) {
        final num s when s.isFinite && s >= 0 => s.round(),
        _ => null,
      },
      // v0.18.163: the road distance this price used (Plan your ride km).
      tripMeters: switch (map['tripMeters']) {
        final num m when m.isFinite && m >= 0 => m.round(),
        _ => null,
      },
      // route-eta-2026-12-01: the nearest available driver's pickup time.
      pickupEtaSeconds: switch (map['pickupEtaSeconds']) {
        final num s when s.isFinite && s >= 0 => s.round(),
        _ => null,
      },
      // v0.18.200 (contract.json#busyCategory): busy = no free driver now.
      availability: QuoteAvailability.fromWire(map['availability']),
      // PICKUP-CIRCLE-300 (contract.json#pickupLock.circle.quoteField).
      pickupLockMeters: switch (map['pickupLockMeters']) {
        final num m when m.isFinite && m > 0 && m <= 1000 => m.round(),
        _ => 0,
      },
      // v0.18.167 (contract.json#googleRouteLine): the Google line only.
      routePolyline: switch ((map['routeSource'], map['routePolyline'])) {
        ('google', final String line) when line.isNotEmpty => line,
        _ => null,
      },
    );
  }

  /// A contract `Place`: `{address?, lat, lng}` (address at most 512).
  static Map<String, dynamic> contractPlace(
    double lat,
    double lng, [
    String? address,
  ]) {
    final label = address?.trim();
    return {
      if (label != null && label.isNotEmpty)
        'address': label.length > 512 ? label.substring(0, 512) : label,
      'lat': lat,
      'lng': lng,
      // AIRPORT-TERMINAL (contract v0.18.224): a place at exactly a picked
      // airport point names it; the server checks it and writes the label.
      if (AirportPlaceMemory.pointIdAt(lat, lng) case final id?)
        'airportPointId': id,
    };
  }

  /// The asked trip as map points: pickup, every stop, drop-off.
  static List<LatLng> _tripWaypoints(Map<String, dynamic> body) {
    LatLng? at(Object? raw) =>
        raw is Map && raw['lat'] is num && raw['lng'] is num
        ? LatLng((raw['lat'] as num).toDouble(), (raw['lng'] as num).toDouble())
        : null;
    final points = <LatLng>[];
    for (final raw in [
      body['pickup'],
      ...?(body['stops'] as List?),
      body['dropoff'],
    ]) {
      final point = at(raw);
      if (point == null) return const <LatLng>[];
      points.add(point);
    }
    return points;
  }

  static Map<String, dynamic>? _placeOf(Object? raw) {
    if (raw is! Map || raw['lat'] is! num || raw['lng'] is! num) return null;
    return Map<String, dynamic>.from(raw);
  }
}

/// `400 invalid_request` reason `airport_point_invalid`: the terminal the
/// rider picked is not offered any more (contract.json#airportPickup).
bool isAirportPointGoneError(Object error) =>
    error is ApiError &&
    error.statusCode == 400 &&
    error.detail == 'airport_point_invalid';

/// The server priced the route and gave no quote for [categoryId]: the
/// pickup's zone does not offer it (contract `POST /quotes` without
/// `categoryIds` answers every category the zone has).
class QuoteCategoryNotOffered implements Exception {
  const QuoteCategoryNotOffered(this.categoryId);

  final String categoryId;

  @override
  String toString() => 'QuoteCategoryNotOffered($categoryId)';
}

/// The route a contract quote was priced for, as the server echoed it.
class QuotedRoute {
  const QuotedRoute({
    required this.pickup,
    required this.dropoff,
    this.stops = const [],
    required this.expiresAt,
  });

  /// After this the quote can no longer be booked.
  final DateTime expiresAt;

  final Map<String, dynamic> pickup;
  final Map<String, dynamic> dropoff;
  final List<Map<String, dynamic>> stops;
}

class _QuoteBatch {
  _QuoteBatch(this.at, this.quotes) {
    // An unawaited failure is handled by the caller that awaits it.
    quotes.ignore();
  }

  final DateTime at;
  final Future<Map<String, RideQuote>> quotes;
}
