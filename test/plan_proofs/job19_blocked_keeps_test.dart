import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';

import '../driver_profile/driver_profile_wiring_test.dart' as driver;
import '../journeys/rider_cancel_test.dart' as cancel;
import '../live_location/live_location_v0_18_144_test.dart' as location;
import '../messages/g9_2_chat_options_test.dart' as chat;
import '../safety/share_trip_followups_test.dart' as share_again;
import '../safety/share_trip_link_s10_test.dart' as share;

/// Plan job 19 (contract runningRide): what a blocked rider with a ride that
/// is going keeps. Each part's own tests run again with the rider blocked.
/// Keep waiting: `job19_blocked_buttons_test.dart`; "On my way":
/// `job19_blocked_during_ride_test.dart`.
void main() {
  const banned = RiderModeration(level: ModerationLevel.banned);
  final kept = <String, void Function()>{
    'Share trip': share.main,
    'Share trip, again': share_again.main,
    "the driver's photo and profile": driver.main,
    'live location': location.main,
    'cancel, with the reason once a driver is found': cancel.main,
    'quick answers and translation': chat.main,
  };
  for (final part in kept.entries) {
    group('blocked rider, ${part.key}:', () {
      setUp(() {
        AppScope.instance;
        RiderModeration.current.value = banned;
      });
      tearDown(() {
        expect(RiderModeration.current.value, banned, reason: 'test setup');
        RiderModeration.current.value = RiderModeration.none;
      });
      part.value();
    });
  }
}
