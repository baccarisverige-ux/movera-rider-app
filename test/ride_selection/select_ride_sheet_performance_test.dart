import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_badge.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/ride_selection/application/live_eta_poller.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';
import '../zone_config/zone_config_fakes.dart';
import 'choose_ride_v38_harness.dart'
    show v38FrameLine, v38ListTile, v38RowsSeen;

/// Owner (iPhone PWA): the categories sheet was slow to slide. The sheet
/// moves over the map, which on the web is a platform view, so every frame
/// of the drag already costs the engine a re-composite; on top of that each
/// drag tick rebuilt the whole sheet (every row, its fonts and times) and
/// the cars gliding on the map redrew the map under the finger. These pin
/// the structure that keeps a drag tick cheap
/// (docs/select-ride-sheet-performance.md).

class _Quotes implements QuoteRepository {
  _Quotes({this.eta = false});
  final bool eta;

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) => Future<RideQuote>.value(
    RideQuote(
      id: 'q-$rideType',
      rideType: rideType,
      totalMinor: 25900,
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'sig',
      pickupEtaSeconds: eta ? 300 : null,
      tripSeconds: eta ? 600 : null,
    ),
  );
}

/// v0.18.204: every category live, measured just now.
class _LiveAll implements PickupEtaSource {
  _LiveAll(this.clock);
  final DateTime Function() clock;
  @override
  Future<PickupEtaAnswer> at(GeoPoint pickup) {
    final now = clock();
    return Future.value(
      PickupEtaAnswer(
        serverTime: now,
        pollAfter: const Duration(seconds: 12),
        staleAfter: const Duration(seconds: 30),
        readings: {
          for (final id in const [
            'economy',
            'comfort',
            'premium',
            'xl',
            'priority',
            'electric',
          ])
            id: PickupEtaReading(
              categoryId: id,
              etaSeconds: 300,
              live: true,
              measuredAt: now,
            ),
        },
      ),
    );
  }
}

class _NoCars implements NearbyCarsSource {
  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) async =>
      const NearbyCarsAnswer(cars: [], refresh: Duration(seconds: 30));
}

/// One car that is somewhere else on every answer, so the map glides it
/// (80 ms ticks) after each one.
class _MovingCar implements NearbyCarsSource {
  int answers = 0;

  @override
  Future<NearbyCarsAnswer> near(GeoPoint point) async {
    answers += 1;
    return NearbyCarsAnswer(
      cars: [
        NearbyCar(
          key: 'car-1',
          latitude: 59.3326 + 0.002 * answers,
          longitude: 18.0649,
          heading: 90,
        ),
      ],
      refresh: const Duration(milliseconds: 500),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  double sheetTop(WidgetTester tester) => tester
      .getTopLeft(find.byKey(const ValueKey('select-ride-sheet-handle')))
      .dy;

  Future<RideSelectionController> pumpSelectRide(
    WidgetTester tester, {
    NearbyCarsSource? cars,
    PickupEtaSource? live,
    bool eta = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selection = RideSelectionController(quotes: _Quotes(eta: eta));
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          // Full addresses (with the city): a short label makes the top
          // bar ask the map service once (996ee2f), whose 6 s timeout timer
          // would outlive these short tests; this file is not about the
          // top bar.
          pickupAddress: 'Sergels torg, Stockholm',
          destinationAddress: 'Odenplan, Stockholm',
          pickupPosition: const LatLng(59.3326, 18.0649),
          destinationPosition: const LatLng(59.3429, 18.0496),
          pickupAlreadyConfirmed: true,
          selection: selection,
          nearbyCars: cars ?? _NoCars(),
          pickupEta: live,
        ),
      ),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('select-ride-map')), findsOneWidget);
    return selection;
  }

  /// A finger on the title row, moved [steps] times by [step] with a frame
  /// between each move; left down.
  Future<TestGesture> dragSheet(
    WidgetTester tester, {
    required Offset step,
    int steps = 12,
  }) async {
    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    // Owner 2026-12-10 (handle-only top): on the handle's strip (the
    // header under it is gone; 32 pt lower is the first card or the chips).
    final start = tester.getCenter(handle);
    final gesture = await tester.startGesture(start);
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(step);
      await tester.pump(const Duration(milliseconds: 16));
    }
    return gesture;
  }

  /// Plan job 11: in a slide only the logo's padding follows the sheet; the
  /// pins, the cars and the route line stay the very same objects (nothing
  /// is drawn again for them).
  bool sameMap(CustomGoogleMap a, CustomGoogleMap b) =>
      identical(a.markers, b.markers) && identical(a.polylines, b.polylines);

  testWidgets(
    'a drag tick rebuilds neither the map nor the rows, only what moves',
    (tester) async {
      await pumpSelectRide(tester);
      final map = find.byKey(const ValueKey('select-ride-map'));
      final list = find.byKey(const ValueKey('select-ride-list'));
      final mapBefore = tester.widget<CustomGoogleMap>(map);
      final listBefore = tester.widget<ListView>(list);
      final firstRowBefore = tester.widget<RidePicture>(
        find.byType(RidePicture).first,
      );
      final topBefore = sheetTop(tester);

      // Up from the middle stop towards the full stop (the descriptions
      // grow in), and back down past the middle (the list fades out).
      var gesture = await dragSheet(tester, step: const Offset(0, -20));
      expect(sheetTop(tester), lessThan(topBefore - 100));
      expect(sameMap(tester.widget<CustomGoogleMap>(map), mapBefore), isTrue);
      expect(identical(tester.widget<ListView>(list), listBefore), isTrue);
      expect(
        identical(
          tester.widget<RidePicture>(find.byType(RidePicture).first),
          firstRowBefore,
        ),
        isTrue,
      );
      await gesture.up();
      await settle(tester);

      // The full stop is now at the very top, so 16 steps of 30 pt are
      // needed to pass below the middle stop.
      gesture = await dragSheet(tester, step: const Offset(0, 30), steps: 16);
      expect(sheetTop(tester), greaterThan(topBefore + 60));
      expect(sameMap(tester.widget<CustomGoogleMap>(map), mapBefore), isTrue);
      expect(identical(tester.widget<ListView>(list), listBefore), isTrue);
      await gesture.up();
      await settle(tester);
    },
  );

  testWidgets('the descriptions and the low row still follow the sheet', (
    tester,
  ) async {
    await pumpSelectRide(tester);
    // Owner v38 (mockup-middle-like-low-3stops): the description shows at
    // every stop. CHOOSE-RIDE-REDESIGN 4 (deliberate update): the old tag
    // row that came in towards FULL is gone; the chosen ride's badge sits
    // on its frame edge at MIDDLE and FULL alike (it no longer follows the
    // sheet, so no row grows during the drag).
    // Owner 2026-12-10: the badge line follows the sheet again: it grows in
    // towards FULL with the chosen description (none at MIDDLE or LOW).
    final badge = find.byKey(const ValueKey('select-ride-badge-economy'));
    final badgeReveal = find.byKey(
      const ValueKey('select-ride-badge-reveal-economy'),
    );
    double badgeHeight() => tester.getSize(badge.first).height;
    double badgeRoom() => tester.getSize(badgeReveal.first).height;
    // Exact-v2 mockup (owner after TestFlight 92): the other rows show their
    // description at every stop; the chosen ride's (Movera, economy) grows
    // in with the sheet towards FULL: none at MIDDLE (was shown).
    final chosenNote = find.byKey(
      const ValueKey('select-ride-note-reveal-economy'),
    );
    double chosenNoteHeight() => tester.getSize(chosenNote.first).height;
    // New rider design (owner 2027-01-02): the chosen ride shows its description and its
    // badge at every stop, the others their description at FULL only.
    expect(chosenNoteHeight(), 20);
    double xlNoteRoom() => tester
        .getSize(find.byKey(const ValueKey('select-ride-note-reveal-xl')).first)
        .height;
    expect(xlNoteRoom(), 0);
    // Middle stop: the chosen ride's badge, the low row is off.
    // Exact-v2 mockup (owner after TestFlight 92): the frame-edge badge is
    // 15 pt tall (was 20). Owner after TestFlight 92: the badge is the
    // chosen frame's last line, a 20 pt pill (was the 15 pt edge badge).
    // Owner 2026-12-10: none at MIDDLE (was shown).
    expect(badgeRoom(), 22);
    // Owner (final): no LOW card over the list; at MIDDLE the other rides
    // show with the chosen one.
    expect(v38RowsSeen(tester), contains('economy'));
    expect(v38RowsSeen(tester).length, greaterThan(1));
    final gesture = await dragSheet(
      tester,
      step: const Offset(0, -30),
      steps: 14,
    );
    await gesture.up();
    await settle(tester);
    // Full: the chosen ride's description and its badge line are in (the
    // 20 pt pill and 5 above it: plan B14, one point went to the
    // description, which was cut).
    expect(badgeHeight(), RideBadge.lineHeight);
    expect(badgeRoom(), closeTo(22, 0.5));
    expect(chosenNoteHeight(), 20);
    expect(xlNoteRoom(), closeTo(20, 0.5));

    final down = await dragSheet(tester, step: const Offset(0, 40), steps: 14);
    await down.up();
    await settle(tester);
    // Low stop: only the chosen ride.
    // Owner (final): no LOW card over the list and no fade; the chosen row
    // itself is drawn on the pay card (it swaps places with the rows above
    // it) and no other row shows above the pay row.
    expect(v38RowsSeen(tester), ['economy']);
    expect(
      tester.getRect(v38ListTile('economy')).bottom,
      closeTo(v38FrameLine(tester), 0.5),
    );
  });

  // Plan job 11: with the map in step (phones) no flight is asked at all;
  // the web keeps this way.
  testWidgets(
    'no camera update while the finger moves; one when it settles (web)',
    (tester) async {
      selectRideMapFollowsSheet = false;
      addTearDown(() => selectRideMapFollowsSheet = true);
      final fits = <GeoPoint>[];
      AppScope.instance.maps.debugOnFitBounds = (_, a, __) => fits.add(a);
      AppScope.instance.maps.debugOnCameraCommand = (_, target) =>
          fits.add(target);
      addTearDown(() {
        AppScope.instance.maps
          ..debugOnFitBounds = null
          ..debugOnCameraCommand = null;
      });
      await pumpSelectRide(tester);
      fits.clear();

      // RIDER-CHOOSE-RIDE-V38: down to LOW (FULL keeps MIDDLE's framing and
      // with the v38 stops this drag up now ends on FULL: no camera command).
      final gesture = await dragSheet(
        tester,
        step: const Offset(0, 14),
        steps: 14,
      );
      expect(fits, isEmpty, reason: 'the camera stays put under the finger');
      await gesture.up();
      await settle(tester);
      expect(fits.length, 1, reason: 'one fit for the stop it settles on');
    },
  );

  testWidgets('the gliding cars do not redraw the map under the finger', (
    tester,
  ) async {
    final cars = _MovingCar();
    await pumpSelectRide(tester, cars: cars);
    final map = find.byKey(const ValueKey('select-ride-map'));
    // The first answer is in; the second (a moved car) lands 500 ms later
    // and starts a glide of 80 ms ticks.
    expect(cars.answers, greaterThanOrEqualTo(1));
    final mapBefore = tester.widget<CustomGoogleMap>(map);

    final gesture = await dragSheet(
      tester,
      step: const Offset(0, -4),
      steps: 50,
    );
    expect(cars.answers, greaterThanOrEqualTo(2));
    expect(
      sameMap(tester.widget<CustomGoogleMap>(map), mapBefore),
      isTrue,
      reason: 'no glide tick reaches the map while the sheet is dragged',
    );

    await gesture.up();
    // RIDER-CHOOSE-RIDE-V38: the cars wait until the sheet rests. After
    // the lift the sheet still snaps (CHOOSE-RIDE-REDESIGN R-5: 420 ms, was
    // 300) and the ticks stay paused while it moves, so the first tick
    // lands after the snap: 7 pumps (700 ms) cover the snap and a tick.
    for (var i = 0; i < 7; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      sameMap(tester.widget<CustomGoogleMap>(map), mapBefore),
      isFalse,
      reason: 'the cars catch up once the finger lets go',
    );
    await settle(tester);
  });

  // RIDER-CHOOSE-RIDE-V38 (Fable 10): the cars stop ticking from the moment
  // a finger touches the sheet, before it moves (no drag slop needed).
  testWidgets('a finger resting on the sheet pauses the car ticks', (
    tester,
  ) async {
    final cars = _MovingCar();
    await pumpSelectRide(tester, cars: cars);
    final map = find.byKey(const ValueKey('select-ride-map'));
    final mapBefore = tester.widget<CustomGoogleMap>(map);
    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    final gesture = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(cars.answers, greaterThanOrEqualTo(2));
    expect(
      sameMap(tester.widget<CustomGoogleMap>(map), mapBefore),
      isTrue,
      reason: 'no car tick while the finger only rests on the sheet',
    );
    await gesture.up();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      sameMap(tester.widget<CustomGoogleMap>(map), mapBefore),
      isFalse,
      reason: 'the cars catch up once the finger lets go',
    );
    await settle(tester);
  });

  // Fable final read (v0.18.204 live pickup ETA): the drag stays cheap with
  // a live answer. RIDER-CHOOSE-RIDE-V38 (Fable fix 1 + 6): the rows show
  // plain grey "N min" and the pulse never starts; a drag tick rebuilds no
  // row.
  testWidgets(
    'with a live answer (v38: no pulse), a drag tick rebuilds no row',
    (tester) async {
      final saved = AppScope.instance.riderConfig;
      addTearDown(() {
        AppScope.instance.riderConfig = saved;
        LiveEtaPoller.debugElapsed = null;
      });
      AppScope.instance.riderConfig = EditedZoneConfigs({
        'Z001': {
          'features': {'livePickupEta': true},
        },
      });
      final start = tester.binding.clock.now();
      LiveEtaPoller.debugElapsed = () =>
          tester.binding.clock.now().difference(start);
      await pumpSelectRide(
        tester,
        eta: true,
        live: _LiveAll(() => tester.binding.clock.now().toUtc()),
      );
      expect(find.byKey(const ValueKey('eta-pill-pulse')), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'select-ride-minutes-',
              ),
        ),
        findsWidgets,
      );
      final map = find.byKey(const ValueKey('select-ride-map'));
      final list = find.byKey(const ValueKey('select-ride-list'));
      final mapBefore = tester.widget<CustomGoogleMap>(map);
      final listBefore = tester.widget<ListView>(list);
      final rowBefore = tester.widget<RidePicture>(
        find.byType(RidePicture).first,
      );
      final topBefore = sheetTop(tester);
      final gesture = await dragSheet(tester, step: const Offset(0, -20));
      expect(sheetTop(tester), lessThan(topBefore - 100));
      expect(sameMap(tester.widget<CustomGoogleMap>(map), mapBefore), isTrue);
      expect(identical(tester.widget<ListView>(list), listBefore), isTrue);
      expect(
        identical(
          tester.widget<RidePicture>(find.byType(RidePicture).first),
          rowBefore,
        ),
        isTrue,
      );
      await gesture.up();
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    },
  );
}
