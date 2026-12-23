import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

/// Whether a blocked rider has a ride that is going.
enum RideGoing { unknown, yes, no }

/// Plan job 19, safety: a blocked rider keeps a ride that is going (driver,
/// chat, safety) on the screen until it has ended; only then the paused /
/// blocked screen shows. A booked ride whose driver is not on the way yet is
/// not a ride that is going.
///
/// The server's active trip decides. Until it is read the ride on this phone
/// counts; without one the answer is [RideGoing.unknown] and the app stays
/// open, with SOS and support, and asks again.
class BlockedRideWatch extends ChangeNotifier {
  BlockedRideWatch({
    RideSession? ride,
    Future<RideSnapshot?> Function()? read,
    Future<void> Function()? open,
  }) : _ride = ride ?? AppScope.instance.ride,
       _read = read ?? debugRead ?? AppScope.instance.activeTrips.fetchActive,
       _open = open ?? RideRestoreCoordinator.instance.resumeIfNeeded;

  /// Tests: the server's active trip behind the whole app.
  @visibleForTesting
  static Future<RideSnapshot?> Function()? debugRead;

  /// The wait before the next read, longer after each failed one.
  static const readEvery = Duration(seconds: 8);
  static const firstRetry = Duration(seconds: 2);

  final RideSession _ride;
  final Future<RideSnapshot?> Function() _read;
  final Future<void> Function() _open;

  bool get _asksServer =>
      debugRead != null ||
      AppScope.instance.activeTrips is ServerBackedRepository;

  bool _on = false;
  bool _disposed = false;
  bool _wasGoing = false;
  RideGoing _answer = RideGoing.unknown;
  String? _overId;
  int _round = 0;
  int _failures = 0;
  Timer? _next;

  RideGoing get value => _going ? RideGoing.yes : _answer;

  /// This phone shows or keeps a ride that has not ended.
  bool get _going {
    final status = _ride.status;
    // cancelledByDriver before pickup: the same trip looks for a new driver.
    final live =
        status.isSearching ||
        status.isMatched ||
        status == RideStatus.cancelledByDriver;
    return live &&
        (_overId == null || _ride.rideId != _overId) &&
        !_ride.isBookedAhead(_ride.rideId, status) &&
        (RideSnapshotStore.rideLive.value ||
            AppScope.instance.rideLive.onRideScreen);
  }

  /// The rider is blocked: watch the ride.
  void start() {
    if (_on) return;
    _on = true;
    _answer = RideGoing.unknown;
    _overId = null;
    _wasGoing = _going;
    _ride.statusListenable.addListener(_changed);
    RideSnapshotStore.rideLive.addListener(_changed);
    AppScope.instance.rideLive.addListener(_changed);
    RiderModeration.refusals.addListener(_refused);
    unawaited(_ask());
  }

  /// The block ended.
  void stop() {
    if (!_on) return;
    _on = false;
    _round++;
    _failures = 0;
    _next?.cancel();
    _ride.statusListenable.removeListener(_changed);
    RideSnapshotStore.rideLive.removeListener(_changed);
    AppScope.instance.rideLive.removeListener(_changed);
    RiderModeration.refusals.removeListener(_refused);
  }

  /// The server refuses a ride's calls once it has ended: the end may have
  /// been missed here, so the server is asked again.
  void _refused() {
    if (!_going || (_next?.isActive ?? false)) return;
    _next = Timer(firstRetry, () => unawaited(_ask()));
  }

  void _changed() {
    final going = _going;
    if (going == _wasGoing) return;
    _wasGoing = going;
    if (!going) {
      final status = _ride.status;
      if (status.isCompletedSurface ||
          (status.isTerminal && status != RideStatus.cancelledByDriver)) {
        // The ride ended here: a read that started before no longer counts.
        _round++;
        _next?.cancel();
        _answer = RideGoing.no;
      } else {
        _answer = RideGoing.unknown;
        unawaited(_ask());
      }
    }
    _tell();
  }

  Future<void> _ask() async {
    final round = ++_round;
    _next?.cancel();
    Duration? again;
    try {
      // A cold start opens the ride kept on this phone first.
      await RideRestoreCoordinator.instance.firstRootResolved;
      final trip = await _read();
      if (!_on || round != _round) return;
      _failures = 0;
      final going =
          trip != null &&
          !trip.status.isTerminal &&
          !trip.status.isCompletedSurface &&
          !_ride.isBookedAhead(trip.rideId, trip.status);
      _answer = going ? RideGoing.yes : RideGoing.no;
      // The server has no ride that is going: the copy on this phone is old.
      // A build without a server has only that copy.
      _overId = !going && _asksServer ? _ride.rideId : null;
      _wasGoing = _going;
      if (going && !_going) {
        again = readEvery;
        unawaited(_open());
      }
    } catch (error) {
      if (!_on || round != _round) return;
      if (error is ApiError && error.detail == 'account_suspended') {
        // The server keeps this read from a blocked rider: only a ride on
        // this phone can be known.
        _answer = RideGoing.no;
      } else {
        AppLog.warning(
          'blocked.ride_not_read',
          extra: {'error': error.runtimeType.toString()},
        );
        again = firstRetry * (1 << _failures.clamp(0, 4));
        _failures++;
      }
    }
    if (again != null) _next = Timer(again, () => unawaited(_ask()));
    _tell();
  }

  /// A ride changes while the tree builds too: tell after that frame.
  void _tell() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }
}
