// Owner TestFlight 102 (iPhone, Activity > Rides > Completed): the first,
// open card showed its route map and the "38.9 km" pill, then about 600 pt
// of white: no details, no car, no Rebook / Get help, and only one card.
//
// Cause: Home's tab layer put a PointerInterceptor (on iOS a native view)
// under the whole tab page; the open card's Google map (a second native
// view) inside it made iOS drop everything painted after the map, leaving
// its space white. Same cause as RIDE-DETAILS (the past-ride sheet). The
// tab layer keeps the interceptor on the web only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import 'rides_expand_harness.dart';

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
  });

  final map = find.byKey(const ValueKey('history-route-map'));

  testWidgets('no native pointer view sits under the open card\'s map (iOS '
      'drops what is painted after the map)', (t) async {
    await pumpExpandRides(t, tab: 1);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(map, findsOneWidget, reason: 'the live route map is open');
    final intercepting = t
        .widgetList<PointerInterceptor>(
          find.ancestor(of: map, matching: find.byType(PointerInterceptor)),
        )
        .where((p) => p.intercepting);
    expect(intercepting, isEmpty);
  });

  testWidgets('the open card shows its details, car and buttons under the '
      'map, and the next cards follow', (t) async {
    await pumpExpandRides(t, tab: 1);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    final first = completedRides.first.reservationId;
    for (final part in [
      find.byKey(const ValueKey('ride-card-route-pill')),
      find.byKey(const ValueKey('ride-card-car')),
      find.byKey(ValueKey('ride-card-rebook-$first')),
      find.byKey(ValueKey('ride-card-help-$first')),
    ]) {
      expect(part.hitTestable(), findsWidgets, reason: '$part');
    }
    final mapBottom = t.getRect(map).bottom;
    final rebook = t.getRect(find.byKey(ValueKey('ride-card-rebook-$first')));
    expect(rebook.top, greaterThan(mapBottom));
    // The second ride's card follows the first.
    final second = completedRides[1].reservationId;
    final next = find.byKey(ValueKey('ride-card-tap-$second'));
    expect(next, findsOneWidget);
    expect(t.getRect(next).top, greaterThan(rebook.bottom));
  });
}
