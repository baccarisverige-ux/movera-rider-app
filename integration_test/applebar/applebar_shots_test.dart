import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

import '../../test/ride_selection/choose_ride_v38_harness.dart'
    show v38CatalogApi;
import 'applebar_base_shots_test.dart';

/// APPLEBAR simulator proof on this branch: the generic shots
/// (applebar_base_shots_test.dart) plus, at each state, the one bar top
/// (NativeGlassTabBar.barTop, from Swift's measure) and the content end.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('APPLEBAR simulator shots', (t) async {
    await NativeGlassTabBar.warmUp();
    // ignore: avoid_print
    print('APPLEBAR_SUPPORTED ${NativeGlassTabBar.supported}');
    Future<void> shot(String name) async {
      await applebarWait(t, 1500);
      final media = MediaQuery.of(
        t.element(find.byType(Home, skipOffstage: false)),
      );
      final inset = media.padding.bottom;
      String f(double v) => v.toStringAsFixed(2);
      final sheet = find.byKey(const ValueKey('home-sheet-surface'));
      // ignore: avoid_print
      print(
        'APPLEBAR_NUMBERS $name screen ${f(media.size.width)}x'
        '${f(media.size.height)} safeBottom ${f(inset)} | barTop '
        '${NativeGlassTabBar.barTop.value == null ? 'today\'s bar' : 'measured'} '
        '${f(HomeSheetScroll.barTopFromBottom(inset))} from the bottom | '
        'content end ${f(HomeSheetScroll.contentEndFromBottom(inset))}'
        '${sheet.evaluate().isEmpty ? '' : ' | sheet top ${f(t.getRect(sheet.first).top)}'}',
      );
      // ignore: avoid_print
      print('APPLEBAR_SHOT $name');
      await applebarMark(
        name,
        state: () => sheet.evaluate().isEmpty
            ? 'no sheet'
            : 'sheet top ${f(t.getRect(sheet.first).top)}',
      );
      await applebarWait(t, 1000);
    }

    await applebarShots(t, shot: shot);
    // The 4th tab: Schedule is an action (it opens its own flow; the bar
    // goes back to Home). The picture shows what a tap on it does.
    await applebarNativeTap(2);
    await shot('schedule');
    // PLANRIDE-DEST-TEXT (Fable 2026-12-08): Plan your ride with typed
    // text, next to the hint shot above.
    final dest = find.byKey(const ValueKey('route-picker-field-destination'));
    if (dest.evaluate().isNotEmpty) {
      await t.enterText(dest, 'Arlan');
      await applebarWait(t, 1500);
      await shot('schedule-typed');
      // CHOOSE-MAP-KEYBOARD-DOWN-ONLY: keyboard down, the white bar shows.
      FocusManager.instance.primaryFocus?.unfocus();
      await applebarWait(t, 1500);
      await shot('schedule-keyboard-down');
    }
    await t.binding.handlePopRoute();
    await applebarWait(t, 1500);
    // Fable: the bubble does not stay on Schedule once its flow closes.
    await shot('after-schedule');
    // HOME-LOW-STOP-TUCK: the LOW stop (map + Where to + bar), the tuck
    // halfway under a held finger, and a recorded drag LOW <-> MIDDLE.
    final sheetBox = find.byKey(const ValueKey('home-sheet-surface'));
    Offset grabAt() {
      final r = t.getRect(sheetBox.first);
      return Offset(r.left + 40, r.top + 12);
    }

    final middleTop = t.getRect(sheetBox.first).top;
    await t.flingFrom(grabAt(), const Offset(0, 120), 1500);
    await applebarWait(t, 1500);
    await shot('home-low');
    final lowTop = t.getRect(sheetBox.first).top;
    final held = await t.startGesture(grabAt());
    final half = (middleTop - lowTop) / 2;
    for (var k = 1; k <= 20; k++) {
      await held.moveBy(Offset(0, half / 20));
      await t.pump(const Duration(milliseconds: 16));
    }
    await shot('home-mid-drag');
    await held.up();
    await applebarWait(t, 1500);
    await shot('video-start');
    for (final dy in [-1.0, 1.0, -1.0]) {
      final g = await t.startGesture(grabAt());
      for (var k = 1; k <= 40; k++) {
        await g.moveBy(Offset(0, dy * (middleTop - lowTop).abs() / 40));
        await applebarWait(t, 25);
      }
      await g.up();
      await applebarWait(t, 1200);
    }
    await shot('video-end');
    // Owner: Choose your ride (the V38 categories) is in the next build:
    // the screen with the built-in ride list (no server).
    final selection = RideSelectionController(
      catalog: RideCatalogController(
        api: v38CatalogApi(null),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: CatalogQuoteRepository(),
      flags: FeatureFlags(),
    );
    unawaited(
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => SelectRide(
            pickupAddress: 'Genetaleden 9',
            destinationAddress: 'Alby centrum',
            pickupPosition: const LatLng(59.2390, 17.8440),
            destinationPosition: const LatLng(59.2390, 17.8540),
            selection: selection,
          ),
        ),
      ),
    );
    await applebarWait(t, 4000);
    await shot('choose-ride');
    // ignore: avoid_print
    print('APPLEBAR_DONE');
  });
}
