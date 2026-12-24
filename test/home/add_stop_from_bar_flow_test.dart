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
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/parkable_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

import '../airport/airport_step.dart';

/// Job 7 idea 2 through the real Home flow. Copied scaffolding from
/// home_route_flow_map_test.dart.
/// Web lifecycle: on the web every Google map a screen mounts is a map the
/// page keeps (google_maps_flutter_web registers each one for the life of
/// the page), so Home must not mount one for the moment between Plan your
/// ride closing and the categories screen opening. Measured before this,
/// one booking created six maps; Home alone accounted for two of them.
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

  Future<void> tapPlus(WidgetTester tester, {bool twice = false}) async {
    await tester.tap(find.byKey(_plus));
    if (twice) await tester.tap(find.byKey(_plus), warnIfMissed: false);
    await _waitFor(tester, find.byType(RoutePickerPage));
    await _settle(tester);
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

  testWidgets('"+" reopens Plan your ride with one new empty stop, focused, '
      'the route unchanged, one map; a double tap opens one', (tester) async {
    await pumpHome(tester);
    final before = await toCategories(tester);
    expect(before.onAddStop, isNotNull);
    expect(before.stops, isEmpty);

    await tapPlus(tester, twice: true);
    expect(find.byType(SelectRide), findsNothing);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    final picker = tester.widget<RoutePickerPage>(find.byType(RoutePickerPage));
    expect(picker.openWithNewStop, isTrue);
    expect(picker.stops, isEmpty, reason: 'the new row is the picker\'s own');
    expect(picker.destinationAddress, before.destinationAddress);
    final focused = tester
        .widgetList<TextField>(find.byType(TextField))
        .where((f) => f.focusNode?.hasFocus ?? false)
        .toList();
    expect(focused, hasLength(1));
    expect(focused.single.controller?.text, isEmpty);
    expect(find.byKey(_homeMap, skipOffstage: false), findsNothing);
    expect(_homeMapsMounted(), 1);
    await tearDownHome(tester);
  });

  testWidgets('Fable 1: closing Plan your ride opened by "+" with no change '
      'returns to Choose your ride with the original route', (tester) async {
    await pumpHome(tester);
    final before = await toCategories(tester);
    await tapPlus(tester);

    await tester.tap(_pickerClose);
    await _waitFor(tester, find.byType(SelectRide), tries: 40);
    await _settle(tester);
    expect(find.byType(RoutePickerPage), findsNothing);
    final after = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(after.destinationAddress, before.destinationAddress);
    expect(after.pickupAddress, before.pickupAddress);
    expect(after.stops, isEmpty);
    expect(after.onAddStop, isNotNull, reason: '"+" works again');
    expect(find.byKey(_homeMap, skipOffstage: false), findsNothing);
    expect(_homeMapsMounted(), 1, reason: 'never more than one map');

    // Back from there is the usual Back: Plan your ride, then Home.
    await tester.tap(find.byTooltip('Back'));
    await _waitFor(tester, find.byType(RoutePickerPage));
    await _settle(tester);
    await tester.tap(_pickerClose);
    await _settle(tester);
    expect(find.byKey(_homeMap), findsOneWidget);
    await tearDownHome(tester);
  });

  testWidgets('Fable 3: fill the stop and confirm: the "via" line shows it '
      'and the price is asked with it; one map all along', (tester) async {
    await pumpHome(tester);
    await toCategories(tester);
    await tapPlus(tester);
    await fillNewStop(tester, 'KTH');
    expect(_homeMapsMounted(), 1);
    await finishPicker(tester);
    final after = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(after.stops, hasLength(1));
    expect(after.stops.single, contains('KTH'));
    // UI-08: the via line lists the stops the quote was asked with.
    await _waitFor(
      tester,
      find.byKey(const ValueKey('select-ride-via-stops')),
      tries: 40,
    );
    final via = tester.widget<Text>(
      find.byKey(const ValueKey('select-ride-via-stops')),
    );
    expect(via.data, contains('KTH'));
    expect(find.byKey(_homeMap, skipOffstage: false), findsNothing);
    expect(_homeMapsMounted(), 1);
    await tearDownHome(tester);
  });

  testWidgets('Fable 3: the saved-place shortcut: "+" opens Plan your ride '
      'with the right pickup and destination; closing returns', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_home_address': 'Stockholm Arlanda Airport',
    });
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('home-places')));
    await _settle(tester);
    await tester.tap(
      find.byKey(const ValueKey('places-popup-place-home-Home')),
    );
    // AIRPORT-TERMINAL: Home is Arlanda here; its terminal is picked first.
    await pickAirportTerminal(tester);
    await _waitFor(tester, find.byType(SelectRide), tries: 200);
    expect(find.byType(SelectRide), findsOneWidget);
    await _settle(tester);
    final before = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(before.onAddStop, isNotNull);

    await tapPlus(tester);
    final picker = tester.widget<RoutePickerPage>(find.byType(RoutePickerPage));
    expect(picker.openWithNewStop, isTrue);
    expect(picker.destinationAddress, before.destinationAddress);
    expect(picker.pickupAddress, before.pickupAddress);
    expect(_homeMapsMounted(), 1);

    await tester.tap(_pickerClose);
    await _waitFor(tester, find.byType(SelectRide), tries: 40);
    await _settle(tester);
    final after = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(after.destinationAddress, before.destinationAddress);
    expect(after.pickupAddress, before.pickupAddress);
    expect(_homeMapsMounted(), 1);
    await tearDownHome(tester);
  });

  group('Fable 3: the scheduled flow', () {
    late DateTime now;
    setUp(() {
      now = DateTime.now();
      StockholmSchedule.clock = () => now;
    });
    tearDown(() => StockholmSchedule.clock = DateTime.now);

    Future<SelectRide> toScheduledCategories(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('home-places')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('places-popup-later')));
      await pickRoute(tester, waitFor: find.byType(ScheduleDateTimeSelector));
      await tester.tap(find.byKey(const Key('schedule-continue')));
      await _waitFor(tester, find.byType(SelectRide), tries: 60);
      await _settle(tester);
      return tester.widget<SelectRide>(find.byType(SelectRide));
    }

    testWidgets('the time is kept and shown on return', (tester) async {
      await pumpHome(tester);
      final before = await toScheduledCategories(tester);
      final at = before.initialScheduledFor;
      expect(at, isNotNull);
      await tapPlus(tester);
      await fillNewStop(tester, 'KTH');
      await finishPicker(tester);
      expect(find.byType(ScheduleDateTimeSelector), findsNothing);
      final after = tester.widget<SelectRide>(find.byType(SelectRide));
      expect(after.initialScheduledFor, at);
      expect(after.stops, hasLength(1));
      expect(_homeMapsMounted(), 1);
      await tearDownHome(tester);
    });

    testWidgets('a kept time that is now too soon goes through the "too '
        'soon" check', (tester) async {
      await pumpHome(tester);
      final before = await toScheduledCategories(tester);
      final at = before.initialScheduledFor!;
      await tapPlus(tester);
      await fillNewStop(tester, 'KTH');
      // The rider waited: the kept time is now under the lead time.
      now = now.add(const Duration(hours: 2));
      await confirmPicker(tester);
      await _waitFor(tester, find.byType(ScheduleDateTimeSelector), tries: 40);
      expect(find.byType(ScheduleDateTimeSelector), findsOneWidget);
      await tester.tap(find.byKey(const Key('schedule-continue')));
      await _waitFor(tester, find.byType(SelectRide), tries: 60);
      await _settle(tester);
      final after = tester.widget<SelectRide>(find.byType(SelectRide));
      expect(after.initialScheduledFor, isNot(at));
      expect(
        PickupSchedule.stockholm.isLegalPickup(after.initialScheduledFor!, now),
        isTrue,
      );
      await tearDownHome(tester);
    });
  });
}
