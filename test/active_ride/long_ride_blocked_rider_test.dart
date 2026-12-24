import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'long_ride_harness.dart';

/// L-BLOCKED-SHARE, rider (ledger row 910; contract riderModeration
/// runningRide, openSince0_18_245): a blocked rider's going ride keeps
/// exactly the calls of `open`, and "the app hides what is not open for a
/// blocked rider; it never shows a button that the server refuses".
/// POST /trips/{tripId}/long-ride/answer is not in `open`: the server
/// refuses both Accept (a price change) and Continue. So a blocked rider is
/// not asked; with no answer the agreed price stays (longRide.final), and
/// the ride screen's own End button (end-early, open) is unchanged.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late TripServer server;
  late TripFeed feed;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideCheckController.sharedForTest = null;
    AppScope.instance.ride.restoreFromBackend(RideStatus.idle);
    server = TripServer();
    feed = TripFeed();
  });

  tearDown(() => RiderModeration.current.value = RiderModeration.none);

  for (final level in [ModerationLevel.paused, ModerationLevel.banned]) {
    testWidgets('a ${level.name} rider on board is not asked the longer-ride '
        'question (its answer is refused)', (tester) async {
      RiderModeration.current.value = RiderModeration(level: level);
      await pumpRide(tester, server, feed);
      feed.send(ask: longRide());
      await settle(tester);
      // Fails on main: the sheet with Accept and Continue opens.
      expect(find.byType(LongRideSheet), findsNothing);
      expect(server.posts, isEmpty);
    });
  }

  testWidgets('a rider with only a warning is asked as before', (tester) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.warning,
    );
    await pumpRide(tester, server, feed);
    feed.send(ask: longRide());
    await settle(tester);
    expect(find.byType(LongRideSheet), findsOneWidget);
  });
}
