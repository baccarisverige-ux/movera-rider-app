import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/contracts/trip_settlement.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

/// The rides archived on this device (demo/dev).
class LocalRideHistoryRepository implements RideHistoryRepository {
  const LocalRideHistoryRepository();

  @override
  Future<List<Reservation>> loadOnDemand() => OnDemandRideHistoryStore.read();
}

/// `GET /api/v1/rider/trips?cursor=` (C-5, PROPOSED). [loadOnDemand] follows
/// `nextCursor` for at most [maxPages] pages; History reads one page at a
/// time with [loadOnDemandPage].
class ApiRideHistoryRepository
    implements
        RideHistoryRepository,
        PagedRideHistoryRepository,
        SingleRideHistoryRepository,
        ServerBackedRepository {
  ApiRideHistoryRepository({
    required ApiClient api,
    this.maxPages = 5,
    this.categoryLabel,
  }) : _api = api;

  static const path = '/api/v1/rider/trips';

  final ApiClient _api;
  final int maxPages;

  /// The catalog's category names; null is the built-in catalog.
  final CategoryLabel? categoryLabel;

  @override
  Future<List<Reservation>> loadOnDemand() async {
    final rides = <String, Reservation>{};
    String? cursor;
    for (var page = 0; page < maxPages; page++) {
      final result = await loadOnDemandPage(cursor: cursor);
      for (final ride in result.items) {
        rides[ride.reservationId] = ride;
      }
      cursor = result.nextCursor;
      if (cursor == null) break;
    }
    final list = rides.values.toList()
      ..sort((a, b) => b.scheduledPickupAt.compareTo(a.scheduledPickupAt));
    return list;
  }

  @override
  Future<RideHistoryPage> loadOnDemandPage({String? cursor}) async {
    final json = await _api.get(
      cursor == null
          ? path
          : '$path?cursor=${Uri.encodeQueryComponent(cursor)}',
    );
    final rides = <String, Reservation>{};
    // Contract `TripPage {items, nextCursor}`; `trips` is the older key.
    final trips = json['items'] ?? json['trips'];
    if (trips is List) {
      for (final raw in trips) {
        if (raw is! Map) continue;
        final record = _record(Map<String, dynamic>.from(raw));
        if (record != null) rides[record.reservationId] = record;
      }
    }
    final next = json['nextCursor'];
    final list = rides.values.toList()
      ..sort((a, b) => b.scheduledPickupAt.compareTo(a.scheduledPickupAt));
    return RideHistoryPage(
      list,
      nextCursor: next is String && next.isNotEmpty ? next : null,
    );
  }

  @override
  Future<Reservation?> loadRide(String tripId) async =>
      _record(await _api.get(_api.tripPath(tripId)));

  static Object? _cancelledAt(Map<String, dynamic> trip) {
    final cancellation = trip['cancellation'];
    return cancellation is Map ? cancellation['at'] : null;
  }

  /// TRIP END (owner 2026-12-10): the server's optional `endLocation
  /// {lat, lng, address?}`, where the trip really finished.
  static ReservationPlace? _endLocation(Object? raw) {
    if (raw is! Map) return null;
    final lat = raw['lat'];
    final lng = raw['lng'];
    if (lat is! num || lng is! num) return null;
    final address = raw['address'];
    return ReservationPlace(
      label: address is String ? address.trim() : '',
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
  }

  Reservation? _record(Map<String, dynamic> trip) {
    // v0.18.205 guest booking R6: memory only.
    GuestNames.instance.readTrip(trip);
    final snapshot = RideProjection.toSnapshot(
      trip,
      categoryLabel: categoryLabel,
    );
    if (snapshot == null) return null;
    // rider-r5-47: a plain rider cancel is never rated, an end-early is
    // (contract: ratingStatus pending → submitted | skipped), and its
    // `fare` is what the rider paid for the distance driven.
    final rating = TripRatingStatusWire.parse(trip['ratingStatus']);
    // Live sweep 2026-11-02 H-4: v0.18.10 `finish.endedEarly` marks a paid
    // early end too, whatever its rating state (a paid trip, not
    // "Cancelled").
    final finish = trip['finish'];
    final finishedEarly = finish is Map && finish['endedEarly'] == true;
    final endedEarly =
        snapshot.status == RideStatus.cancelledByRider &&
        (finishedEarly ||
            (rating != null && rating != TripRatingStatus.notRequested));
    final reversal = RideProjection.noShowReversal(trip);
    return OnDemandRideHistoryStore.recordFor(
      snapshot,
      terminalStatus: snapshot.status,
      endedEarly: endedEarly,
      charged: endedEarly
          ? TripDiscount.chargedOf({
              ...trip,
              if (finishedEarly && finish['total'] is Map)
                'fare': finish['total'],
            })
          : null,
      // rider-r5-51: `cancellation.at` is stable; `updatedAt` moves with
      // every later rating, payment or refund change.
      endedAt:
          WireTime.tryParse(trip['endedAt']) ??
          WireTime.tryParse(_cancelledAt(trip)) ??
          WireTime.tryParse(trip['updatedAt']),
      // rider-u33: the fee the server charged for a cancel.
      cancellationFee: RideProjection.cancellationFee(trip),
      noShowReversed: reversal.reversed,
      refundedToWallet: reversal.refunded,
      endPlace: _endLocation(trip['endLocation']),
      receiptTotal: TripDiscount.receiptTotalOf(trip),
    );
  }
}
