import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';

/// Plan job 19, safety: a Ride check that waits for the rider's answer stands
/// on top of the paused / blocked screen and its support pages, for that
/// trip only.
class BlockedRideCheck extends StatefulWidget {
  const BlockedRideCheck({super.key});

  /// The server takes a call for help until 30 minutes after the ride; this
  /// screen comes when the ride has ended.
  static const answerWithin = Duration(minutes: 30);

  @override
  State<BlockedRideCheck> createState() => _BlockedRideCheckState();
}

class _BlockedRideCheckState extends State<BlockedRideCheck> {
  final RideCheckController _checks = RideCheckController.shared;
  final _ride = AppScope.instance.ride;
  late final Listenable _changes = Listenable.merge([
    _checks,
    _ride.statusListenable,
  ]);
  String? _checkId;
  String? _overId;
  Timer? _end;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_changed);
    _count();
  }

  @override
  void dispose() {
    _changes.removeListener(_changed);
    _end?.cancel();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(_count);
  }

  void _count() {
    final id = _checks.session?.checkId;
    if (id == _checkId) return;
    _checkId = id;
    _end?.cancel();
    if (id == null) return;
    _end = Timer(BlockedRideCheck.answerWithin, () {
      if (mounted) setState(() => _overId = id);
    });
  }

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
