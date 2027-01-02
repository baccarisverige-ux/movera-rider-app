// CHOOSE-RIDE-REDESIGN R-5 (1): one snap for the sheet and the camera.
// Plan job 11: 340 ms (was 420). This is the flight the web keeps, and the
// phones' way back; in step is tested in job11_map_in_step_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../fixtures/fake_maps_platform.dart';
import '../choose_ride_v38_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });

  // New rider design (owner 2027-01-02): 560 ms, as in his film.
  test('560 ms, ease-out cubic, never past 1, never back', () {
    expect(selectRideSnapDuration, const Duration(milliseconds: 560));
    expect(selectRideSnapCurve, Curves.easeOutCubic);
    var last = 0.0;
    for (var t = 0.0; t <= 1.0; t += 0.01) {
      final v = selectRideSnapCurve.transform(t);
      expect(v, lessThanOrEqualTo(1.0));
      expect(v, greaterThanOrEqualTo(last));
      last = v;
    }
    // Ease-out: most of the way in the first half.
    expect(selectRideSnapCurve.transform(0.5), greaterThan(0.8));
  });

  testWidgets('the sheet and the camera both use selectRideSnapDuration', (
    tester,
  ) async {
    selectRideMapFollowsSheet = false;
    addTearDown(() => selectRideMapFollowsSheet = true);
    await pumpV38(tester);
    expect(v38Sheet(tester).snapAnimationDuration, selectRideSnapDuration);
    final maps = AppScope.instance.maps;
    // Middle -> low by the handle area's drag: the camera goes with it.
    maps.debugLastFitDuration = null;
    maps.debugLastFitCurve = null;
    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    await tester.fling(handle, const Offset(0, 200), 1500);
    await v38Frames(tester, 10);
    expect(maps.debugLastFitDuration, selectRideSnapDuration);
    expect(maps.debugLastFitCurve, selectRideSnapCurve);
    await v38Close(tester);
  });
}
