import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/history/application/on_demand_history_controller.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/support/data/support_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Rides to ask about, newest first, and the cursor of the older ones (null:
/// these are the last).
typedef SupportRidesPage = ({List<SupportRide> rides, String? next});

class SupportController {
  SupportController({
    SupportRepository? store,
    Future<List<Reservation>> Function()? onDemand,
    List<Reservation> Function()? scheduled,
  }) : _store = store ?? SupportRepository(),
       _onDemand = onDemand,
       _scheduled = scheduled;
  final SupportRepository _store;
  final Future<List<Reservation>> Function()? _onDemand;
  final List<Reservation> Function()? _scheduled;
  static const _history = OnDemandHistoryController();

  /// FLOW-8: the rides Support can be asked about are the ones Ride History
  /// shows (finished and cancelled, on-demand and scheduled), newest first.
  Future<List<SupportRide>> loadRides() async {
    final signIn = _signIn;
    final onDemand = await (_onDemand ?? _history.load)();
    final scheduled =
        (_scheduled ?? () => AppScope.instance.reservations.all)();
    final rides = [
      ..._history.combine(scheduled, onDemand, completed: true),
      ..._history.combine(scheduled, onDemand, completed: false),
    ]..sort((a, b) => b.scheduledPickupAt.compareTo(a.scheduledPickupAt));
    return [for (final ride in rides) _remember(rideFor(ride), signIn)];
  }

  /// One page of the same rides, for "Select a ride": older rides are read
  /// on, with the [cursor] of the page before.
  Future<SupportRidesPage> ridesPage({String? cursor}) async {
    final custom = _onDemand;
    if (custom != null) return (rides: await loadRides(), next: null);
    final signIn = _signIn;
    final page = await _history.loadPage(cursor: cursor);
    final scheduled = cursor == null
        ? (_scheduled ?? () => AppScope.instance.reservations.all)()
        : const <Reservation>[];
    final rides = [
      ..._history.combine(scheduled, page.items, completed: true),
      ..._history.combine(scheduled, page.items, completed: false),
    ]..sort((a, b) => b.scheduledPickupAt.compareTo(a.scheduledPickupAt));
    return (
      rides: [for (final ride in rides) _remember(rideFor(ride), signIn)],
      next: page.nextCursor,
    );
  }

  /// The rides read so far, by trip id. In memory only.
  final Map<String, SupportRide> _known = {};

  /// Counts the sign-outs: a list asked before one is not kept after it.
  int _signIn = 0;

  /// Sign-out: the next rider gets none of these rides.
  void clearLocal() {
    _signIn++;
    _known.clear();
  }

  SupportRide _remember(SupportRide ride, int signIn) {
    final trip = tripIdOf(ride);
    if (trip != null && signIn == _signIn) _known[trip] = ride;
    return ride;
  }

  /// The ride of trip [tripId] when the app already knows it.
  SupportRide? knownRide(String tripId) {
    final known = _known[tripId];
    if (known != null) return known;
    for (final ride
        in (_scheduled ?? () => AppScope.instance.reservations.all)()) {
      if (ride.reservationId == tripId ||
          ride.reservationId == 'ondemand-$tripId') {
        return rideFor(ride);
      }
    }
    return null;
  }

  /// [knownRide], else looked for in the newest [pages] pages of rides. Null
  /// when it is not there or cannot be read.
  Future<SupportRide?> findRide(String tripId, {int pages = 3}) async {
    try {
      String? cursor;
      for (var page = 0; page < pages; page++) {
        final known = knownRide(tripId);
        if (known != null) return known;
        final read = await ridesPage(cursor: cursor);
        cursor = read.next;
        if (cursor == null) break;
      }
      return knownRide(tripId);
    } catch (_) {
      return null;
    }
  }

  /// The trip id a Support row stands for (History keys on-demand rides as
  /// `ondemand-<tripId>`). Null when the row has no id.
  static String? tripIdOf(SupportRide? ride) {
    final id = ride?.id?.trim();
    if (id == null || id.isEmpty) return null;
    const prefix = 'ondemand-';
    final trip = id.startsWith(prefix) ? id.substring(prefix.length) : id;
    return trip.isEmpty ? null : trip;
  }

  SupportChatScript chat({SupportRide? ride, bool ticket = false}) =>
      _store.chat(ride: ride, ticket: ticket);

  /// The Support row for a History ride (also "Get help" in History).
  static SupportRide rideFor(Reservation ride) {
    final to = L10n.place(ride.destination.label.trim());
    final charged = ride.receiptTotal ?? ride.chargedFare;
    final currency = charged?.currency ?? ride.currency;
    final fee = ride.cancellationFee;
    return SupportRide(
      id: ride.reservationId,
      reservation: ride,
      title: to.isEmpty ? ride.categoryName : L10n.current.toPlace(to),
      // rider-63: a zone booking reads in its pickup zone's time.
      when: ride.timeZone == null
          ? ride.scheduledPickupAt.toLocal()
          : ride.pickupWallTime,
      // rider-r4-37: an ended-early trip is cancelled but charged, so it
      // shows the server's final fare, as History does.
      price: charged?.major ?? ride.price,
      currency: currency,
      image: ride.categoryImage,
      cancelled: ride.status.isCancelled && !ride.endedEarly,
      // rider-u230: a late-cancel fee shows as History shows it.
      cancellationFee: fee != null && fee.isPositive && fee.currency == currency
          ? fee.major
          : null,
      // rider-r4-38: History shows "Payment failed"; so does Support.
      failed: ride.paymentFailed,
      endedEarly: ride.endedEarly,
    );
  }
}
