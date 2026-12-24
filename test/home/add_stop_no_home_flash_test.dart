// Fable (cause 6), 2026-12-15: "+" on the categories closed them first
// (Home showed while they slid away) and then opened Plan your ride; closed
// with no change, Plan your ride slid away over Home before the categories
// opened again. Plan your ride now opens over the categories, which stay
// under it: Home never shows, on either path (the route from Plan your
// ride, or a saved place).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/parkable_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

import '../airport/airport_step.dart';

Future<void> _waitFor(WidgetTester t, Finder f, {int tries = 50}) async {
  for (var i = 0; i < tries && f.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

const _homeMap = ValueKey('home-map');
const _plus = ValueKey('select-ride-add-stop');

/// The picker's own close control.
final _pickerClose = find
    .descendant(
      of: find.byType(RoutePickerPage),
      matching: find.byIcon(Icons.close_rounded),
    )
    .first;

/// Lets a route transition finish and Home's post-frame parking run.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

int _homeMapsMounted() =>
    CustomGoogleMap.debugMounted.where((key) => key == _homeMap).length;

/// Frames, over [frames] x 16 ms, in which Home is on screen.
Future<int> _homeFrames(WidgetTester tester, {int frames = 90}) async {
  var seen = 0;
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (find.byType(Home).evaluate().isNotEmpty) seen++;
  }
  return seen;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Item 9: Home no longer opens a made-up Stockholm map when no GPS
    // answers; these map tests start from a position this session knows.
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    RideSnapshotStore.epoch = 0;
    CustomGoogleMap.debugMounted.clear();
    // G25 step A: these pin the web rule (every map lives on in the page);
    // on native a covered map stays mounted on purpose
    // (test/home/g25_home_map_survives_cover_test.dart).
    ParkableMap.debugKeepWhileParked = false;
  });
  tearDown(() {
    CustomGoogleMap.debugMounted.clear();
    ParkableMap.debugKeepWhileParked = null;
  });

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Owner decision "Home map start": no GPS answers in tests, so the
    // map opens at the zone default once the start wait is over.
    await tester.pump(homeStartWaitLimit);
    expect(_homeMapsMounted(), 1, reason: 'Home mounts its map once');
  }

  Future<void> tearDownHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    debugDefaultTargetPlatformOverride = null;
  }

  /// Fills Stockholm Central -> Arlanda on Plan your ride and picks it.
  Future<void> pickRoute(WidgetTester tester, {Finder? waitFor}) async {
    await _waitFor(tester, find.byType(RoutePickerPage));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Stockholm Central');
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Arlanda Airport');
    await tester.pump();
    final pick = find.textContaining(
      'Stockholm Arlanda Airport',
      findRichText: true,
    );
    await _waitFor(tester, pick, tries: 30);
    await tester.tap(pick.first);
    // AIRPORT-TERMINAL: Arlanda asks for the terminal first.
    await pickAirportTerminal(tester);
    await _waitFor(tester, waitFor ?? find.byType(SelectRide), tries: 40);
    await _settle(tester);
  }

  /// Where to -> Stockholm Central -> Arlanda: the categories screen.
  Future<SelectRide> toCategories(WidgetTester tester) async {
    await tester.tap(find.text('Where to?'));
    await pickRoute(tester);
    return tester.widget<SelectRide>(find.byType(SelectRide));
  }

  /// Types [text] in the focused new stop and takes the first suggestion.
  Future<void> fillNewStop(WidgetTester tester, String text) async {
    final stop = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.focusNode?.hasFocus ?? false) &&
          (w.controller?.text.isEmpty ?? false),
    );
    expect(stop, findsOneWidget);
    await tester.enterText(stop, text);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('route-picker-row-0')));
    await _settle(tester);
  }

  /// Confirms Plan your ride the way a rider does: the destination's
  /// suggestion again (the stop already moved the focus there).
  Future<void> confirmPicker(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).last, 'Arlanda Airport');
    await tester.pump();
    final pick = find.textContaining(
      'Stockholm Arlanda Airport',
      findRichText: true,
    );
    await _waitFor(tester, pick, tries: 30);
    await tester.tap(pick.first);
    // AIRPORT-TERMINAL: Arlanda asks for the terminal first.
    await pickAirportTerminal(tester);
  }

  Future<void> finishPicker(WidgetTester tester) async {
    await confirmPicker(tester);
    await _waitFor(tester, find.byType(SelectRide), tries: 40);
    await _settle(tester);
  }

  Future<void> plusThenClose(WidgetTester tester) async {
    expect(find.byType(Home), findsNothing, reason: 'covered at the start');
    await tester.tap(find.byKey(_plus));
    final opening = await _homeFrames(tester);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(opening, 0, reason: 'frames with Home between "+" and the picker');
    await _settle(tester);
    await tester.tap(_pickerClose);
    final closing = await _homeFrames(tester);
    await _settle(tester);
    expect(find.byType(SelectRide), findsOneWidget);
    expect(find.byType(RoutePickerPage), findsNothing);
    expect(closing, 0, reason: 'frames with Home after closing, no change');
  }

  testWidgets('"+" and closing with no change: Home never shows', (
    tester,
  ) async {
    await pumpHome(tester);
    await toCategories(tester);
    await plusThenClose(tester);
    // "+" works again, the same way.
    await plusThenClose(tester);
    expect(_homeMapsMounted(), 1);
    await tearDownHome(tester);
  });

  testWidgets('a saved place: "+" and closing with no change: Home never '
      'shows', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_home_address': 'Stockholm Arlanda Airport',
    });
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('home-places')));
    await _settle(tester);
    await tester.tap(
      find.byKey(const ValueKey('places-popup-place-home-Home')),
    );
    await pickAirportTerminal(tester);
    await _waitFor(tester, find.byType(SelectRide), tries: 200);
    await _settle(tester);
    await plusThenClose(tester);
    expect(_homeMapsMounted(), 1);
    await tearDownHome(tester);
  });

  testWidgets('"+" with a new stop: the new categories replace the old '
      'ones; Back goes to Plan your ride, then Home', (tester) async {
    await pumpHome(tester);
    await toCategories(tester);
    await tester.tap(find.byKey(_plus));
    await _waitFor(tester, find.byType(RoutePickerPage));
    await _settle(tester);
    await fillNewStop(tester, 'KTH');
    await finishPicker(tester);
    final after = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(after.stops.single, contains('KTH'));
    // One categories screen and one Plan your ride (under it) in all.
    expect(find.byType(SelectRide, skipOffstage: false), findsOneWidget);
    expect(find.byType(RoutePickerPage, skipOffstage: false), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await _waitFor(tester, find.byType(RoutePickerPage));
    await _settle(tester);
    expect(find.byType(SelectRide, skipOffstage: false), findsNothing);
    await tester.tap(_pickerClose);
    await _settle(tester);
    expect(find.byKey(_homeMap), findsOneWidget);
    await tearDownHome(tester);
  });
}
