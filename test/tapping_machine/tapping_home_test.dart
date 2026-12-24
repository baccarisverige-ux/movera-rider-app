import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:movera_rider/app/deferred_screens.dart';

import '../ride_selection/real_fonts.dart';
import 'machine.dart';

const _steps = int.fromEnvironment('TAP_STEPS', defaultValue: 60);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // The phone's secure store: without it every server call waits for
    // ever in a test, and a busy page looks stuck.
    FlutterSecureStorage.setMockInitialValues({});
    AirportPlaceMemory.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    L10n.use('en');
    debugDefaultTargetPlatformOverride = null;
  });

  for (final seed in seeds(const [1, 2, 3])) {
    testWidgets('tapping machine from Home, seed $seed', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      // Real fonts: the test font draws every letter as a square and makes
      // every text look too wide.
      await tester.runAsync(loadRealFonts);
      // Wallet, Ride history and Chat load on open; loaded now, in real
      // time, so no test inherits a load begun in an earlier one.
      await tester.runAsync(loadDeferredScreens);
      final m = Machine(tester, seed);
      // ignore: avoid_print
      print('tapping machine seed $seed');
      await tester.pumpWidget(m.app(const Home()));
      await m.settle(20);
      await m.check();
      for (var i = 0; i < _steps; i++) {
        await m.step();
        await m.check();
      }
      await tester.pumpWidget(const SizedBox());
      // Let the app's own time limits (up to 60 s) run out after the end.
      await tester.pump(const Duration(seconds: 70));
      // Errors from the last step and the end count too.
      await m.check();
      debugDefaultTargetPlatformOverride = null;
      // ignore: avoid_print
      print(
        'PAGES seed $seed :: ${m.pages.log.where((l) => l.startsWith('push')).map((l) => l.substring(5)).toSet().join(' ; ')}',
      );
      for (final f in m.faults.entries) {
        // ignore: avoid_print
        print('FAULT seed $seed :: ${f.key}\n${f.value}\n');
      }
      expect(newFaults(m), isEmpty, reason: 'seed $seed');
    });
  }
}
