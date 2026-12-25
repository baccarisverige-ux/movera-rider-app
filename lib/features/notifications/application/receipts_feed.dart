import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/history/application/on_demand_history_controller.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';

typedef RidePageReader = Future<RideHistoryPage> Function(String? cursor);

/// The rider's past rides for the receipts of the Notification page: the
/// same pages the Rides page reads.
class ReceiptsFeed extends ChangeNotifier {
  ReceiptsFeed({RidePageReader? read})
    : _read =
          read ??
          ((cursor) =>
              const OnDemandHistoryController().loadPage(cursor: cursor));

  final RidePageReader _read;

  List<Reservation> rides = const [];
  bool loading = false;
  bool failed = false;
  String? _next;

  /// Answers read so far: one that brings nothing new still counts.
  int pages = 0;
  bool _begun = false;
  bool _disposed = false;

  /// Older rides wait on the server.
  bool get more => !_begun || _next != null;

  /// The next page; the first one when nothing is read yet. After a failure
  /// it asks for the same page again.
  Future<void> load() async {
    if (loading || !more) return;
    loading = true;
    failed = false;
    _notify();
    try {
      final page = await _read(_next);
      final known = {for (final ride in rides) ride.reservationId};
      rides = [
        ...rides,
        ...page.items.where((ride) => known.add(ride.reservationId)),
      ];
      _next = page.nextCursor == _next ? null : page.nextCursor;
      _begun = true;
      pages++;
    } catch (error) {
      AppLog.warning('notifications.receipts_read', extra: {'error': '$error'});
      failed = true;
    }
    loading = false;
    _notify();
  }

  /// A ride ended while the page is open: the newest page once more, and
  /// what is new or changed goes on top. Nothing is shown to wait for, and a
  /// failure keeps the page as it is.
  Future<void> readNew() async {
    try {
      final page = await _read(null);
      final fresh = {for (final ride in page.items) ride.reservationId};
      rides = [
        ...page.items,
        ...rides.where((ride) => !fresh.contains(ride.reservationId)),
      ];
      _notify();
    } catch (error) {
      AppLog.warning('notifications.receipts_read', extra: {'error': '$error'});
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
