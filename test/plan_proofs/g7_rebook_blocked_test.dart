import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../history/rides_expand_harness.dart';

/// Session G, G7: a blocked rider (paused or banned) gets no "Rebook" on a
/// History card, the same rule as the end sheets (L-BLOCKED-SEARCH-AGAIN);
/// Get help stays. It follows the level while the list is open.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoogleMapsFlutterPlatform previousPlatform;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previousPlatform = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
  });
  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previousPlatform;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
    RiderModeration.current.value = RiderModeration.none;
  });

  for (final level in [ModerationLevel.paused, ModerationLevel.banned]) {
    testWidgets('${level.name}: no Rebook, Get help stays', (t) async {
      RiderModeration.current.value = RiderModeration(level: level);
      Reservation? rebooked;
      await pumpExpandRides(t, tab: 1, onRebook: (r) => rebooked = r);
      expect(find.text('Rebook'), findsNothing);
      expect(find.text('Get help'), findsWidgets);
      expect(rebooked, isNull);
    });
  }

  testWidgets('the level changes while the list is open', (t) async {
    await pumpExpandRides(t, tab: 1, onRebook: (_) {});
    expect(find.text('Rebook'), findsWidgets);
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.paused,
    );
    await t.pump();
    expect(find.text('Rebook'), findsNothing);
    RiderModeration.current.value = RiderModeration.none;
    await t.pump();
    expect(find.text('Rebook'), findsWidgets);
  });

  testWidgets('a warning only: Rebook stays', (t) async {
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.warning,
    );
    await pumpExpandRides(t, tab: 1, onRebook: (_) {});
    expect(find.text('Rebook'), findsWidgets);
  });
}
