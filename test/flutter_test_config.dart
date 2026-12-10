import 'dart:async';

import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';

/// The looping panel animations stay still in tests so `pumpAndSettle`
/// settles; their own tests switch them on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SlotMotion.enabled = false;
  // No map service answers in widget tests (see TopBarAddressLookup).
  TopBarAddressLookup.enabled = false;
  await testMain();
}
