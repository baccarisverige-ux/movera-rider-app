import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';

/// Plan job 19, safety: a Ride check that waits for the rider's answer stands
/// on top of the paused / blocked screen and its support pages, for that
/// trip only. One the server asks after the ride comes from its push: this
/// screen has no trip to read it from.
class BlockedRideCheck extends StatefulWidget {
  const BlockedRideCheck({super.key});

  /// The server takes an answer until 30 minutes after the ride's end
  /// (`safety.rideCheck.completedWithinMinutes`).
  static const answerWithin = Duration(minutes: 30);

  @override
  State<BlockedRideCheck> createState() => _BlockedRideCheckState();
}

class _BlockedRideCheckState extends State<BlockedRideCheck> {
  final RideCheckController _checks = RideCheckController.shared;
  final _ride = AppScope.instance.ride;
  final _pushed = RideCheckController.pushed;
  late final Listenable _changes = Listenable.merge([
    _checks,
    _ride.statusListenable,
    _pushed,
  ]);
  String? _checkId;
  String? _overId;
  Timer? _end;
  PushPayload? _opening;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_changed);
    _count();
    unawaited(_openPushed());
  }

  @override
  void dispose() {
    _changes.removeListener(_changed);
    _end?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(_count);
    unawaited(_openPushed());
  }

  void _count() {
    final check = _checks.session;
    if (check?.checkId == _checkId) return;
    _checkId = check?.checkId;
    _end?.cancel();
    if (check == null) return;
    final id = check.checkId;
    final ended = LastCompletedRide.forRide(check.rideId)?.completedAt;
    _closeAfter(id, ended);
    if (ended == null) unawaited(_readEnd(id, check.rideId));
  }

  /// [ended] null: not known, so the time runs from now, the first showing.
  void _closeAfter(String id, DateTime? ended) {
    const all = BlockedRideCheck.answerWithin;
    final gone = ended == null
        ? Duration.zero
        : DateTime.now().difference(ended);
    if (gone >= all) {
      _overId = id;
      return;
    }
    _end?.cancel();
    _end = Timer(gone.isNegative ? all : all - gone, () {
      if (mounted) setState(() => _overId = id);
    });
  }

  /// After a restart the ride's end is in the copy kept on this phone.
  Future<void> _readEnd(String id, String rideId) async {
    final kept = await RideSnapshotStore.readForArchive();
    final ended = kept?.completedAt;
    if (!mounted || id != _checkId || ended == null) return;
    if (kept?.rideId?.trim() == rideId) setState(() => _closeAfter(id, ended));
  }

  /// Opens the card of a Ride check push, for a ride of this phone only.
  Future<void> _openPushed() async {
    final push = _pushed.value;
    final check = push?.rideCheck;
    // With a card up it waits: this runs again when that card closes.
    if (push == null || identical(push, _opening) || _checks.session != null) {
      return;
    }
    _opening = push;
    final rideId = push.routedRideId;
    final answerBy = check?.answerBy;
    final trigger = parseRideCheckTrigger(check?.trigger);
    if (check != null &&
        rideId != null &&
        answerBy != null &&
        trigger != null &&
        DateTime.now().isBefore(answerBy.add(BlockedRideCheck.answerWithin)) &&
        await _isMine(rideId) &&
        !await _checks.answered(rideId, check.checkId)) {
      // Answers begun before a restart come back first.
      await _checks.resume(rideId);
      if (!mounted) return;
      await _checks.openServer(
        rideId: rideId,
        checkId: check.checkId,
        trigger: trigger,
      );
    }
    if (identical(_opening, push)) _opening = null;
    if (identical(_pushed.value, push)) _pushed.value = null;
  }

  Future<bool> _isMine(String rideId) async =>
      _ride.rideId?.trim() == rideId ||
      LastCompletedRide.forRide(rideId) != null ||
      (await RideSnapshotStore.readForArchive())?.rideId?.trim() == rideId;

  @override
  Widget build(BuildContext context) {
    final check = _checks.session;
    // A card the rider has begun to answer stays until it is finished.
    if (check != null && check.checkId == _overId && check.answers.isEmpty) {
      return const SizedBox.shrink();
    }
    // Its text field needs an overlay; this stands above the app's own.
    return Overlay.wrap(
      child: RideCheckLayer(
        // The ride of this phone brings back a card after a restart.
        rideId: check?.rideId ?? _ride.rideId,
        controller: _checks,
      ),
    );
  }
}
