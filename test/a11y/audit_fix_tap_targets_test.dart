import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

import '../rider_look/menu_banner_contrast.dart';

/// UI-4 / UI-5 / UI-6: every tap target on the main screens is at least
/// 44 x 44 (iOS HIG), every tappable node has a label, and text passes
/// Flutter's contrast check, at a common phone size and at 320 x 568.
///
/// Screens run on the host platform (no map platform view in tests) with the
/// phone density and tap-target padding, so desktop-compact IconButtons do
/// not count.
/// textContrastGuideline, minus one node: the maps plugin's own Linux
/// placeholder text ("TargetPlatform.linux is not yet supported by the maps
/// plugin"), which only exists in tests and never reaches a rider. Its box
/// is the whole map, so its "contrast" is the histogram of everything drawn
/// over the map, including the sheet (job 7 idea 3: the ETA pill's green
/// moved it). Matched by that exact label only; every other text is
/// checked as before.
///
/// Note (2026-12-05): Select ride @ 390x844 failed on this node only when
/// the whole file ran and passed alone, so state leaks between this file's
/// tests (earlier screens change what Select ride draws at check time).
class _ContrastSkippingMapStub extends MinimumTextContrastGuideline {
  const _ContrastSkippingMapStub();

  static const mapsPluginLinuxStub =
      'TargetPlatform.linux is not yet supported by the maps plugin';

  @override
  bool shouldSkipNode(SemanticsData data) =>
      data.label == mapsPluginLinuxStub || super.shouldSkipNode(data);
}

const _contrastSkippingMapStub = _ContrastSkippingMapStub();

void main() {
  // HOME-RECENT: the screens below run with the Recent flag off (today's
  // Home, with its known CO2-card defect); the "Recent on" entries run the
  // Home riders will see (flag on), with 0 and 3 recent places.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });

  const pickup = LatLng(59.3293, 18.0686);
  const destination = LatLng(59.3326, 18.0649);

  final screens = <String, Widget Function()>{
    'Home': () => const Home(),
    'Home expanded': () => const Home(),
    'Home · Recent on, 0': () => const Home(),
    'Home · Recent on, 3': () => const Home(),
    'Home expanded · Recent on, 0': () => const Home(),
    'Home expanded · Recent on, 3': () => const Home(),
    'Home expanded · Recent on, 10': () => const Home(),
    'Route picker': () => RoutePickerPage(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      stops: const ['Hötorget 1'],
      stopsSupported: true,
      initialField: 'destination',
      finishLabel: 'See prices',
      capture: EarlyInputCapture(),
      here: const GeoPoint(59.33, 18.06),
      homeAddress: 'Kungsgatan 12, Stockholm',
      workAddress: null,
      recent: const ['Drottninggatan 50, Stockholm'],
      onSetFavourite: (_) async => null,
      onPickOnMap: ({required pickup, required address}) async => null,
      onFinish: (_) async => null,
    ),
    'Select ride': () => const SelectRide(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupPosition: pickup,
      destinationPosition: destination,
    ),
    'Menu': () => const RiderMenuPage(),
    'Account': () => AccountHomePage(
      controller: ProfileController(
        store: ProfileRepository(storageKey: 'audit_fix_tap_profile'),
      ),
    ),
    'Payments': () => const WalletAndPaymentsScreen(),
    'Payments tab 2': () => const WalletAndPaymentsScreen(initialTab: 1),
  };

  for (final entry in screens.entries) {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      final name =
          '${entry.key} @ ${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('$name: targets ≥ 44, labelled, readable', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final recentOn = entry.key.contains('Recent on');
        if (recentOn) {
          HomeRecentPlaces.enabled = true;
          SharedPreferences.setMockInitialValues({
            if (entry.key.endsWith(', 10'))
              'movera_recent_addresses': [
                for (var i = 1; i <= 10; i++) 'Place $i, Street $i, Stockholm',
              ],
            if (entry.key.endsWith(', 3'))
              'movera_recent_addresses': const [
                'Arlanda Airport, 190 45 Stockholm-Arlanda',
                'Mall of Scandinavia, Stjärntorget 2, Solna',
                'Odenplan, Stockholm',
              ],
          });
        }
        try {
          await tester.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, __) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                theme: moveraTheme().copyWith(
                  visualDensity: VisualDensity.standard,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
                home: entry.value(),
              ),
            ),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (recentOn) {
            // The stored places are read on a real clock.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            for (var i = 0; i < 5; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
            expect(
              find.byKey(const ValueKey('home-recent-places')),
              entry.key.endsWith(', 0') ? findsNothing : findsOneWidget,
            );
          }
          if (entry.key.startsWith('Home expanded')) {
            final handle = find.bySemanticsLabel('Toggle home panel');
            expect(handle, findsWidgets);
            await tester.timedDrag(
              handle.first,
              const Offset(0, -700),
              const Duration(milliseconds: 300),
              warnIfMissed: false,
            );
            for (var i = 0; i < 15; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          if (entry.key == 'Home expanded' && size.width == 320) {
            // APPLEBAR 1.3: one drag now reaches full, where the known
            // defect HOME-FULL-320-CONTRAST (the half-size CO2 card) shows;
            // every other text must still pass.
            final result = await _contrastSkippingMapStub.evaluate(tester);
            expect(
              _contrastFailures(result.reason),
              everyElement(isIn(_knownCo2Labels)),
              reason: result.reason,
            );
          } else if (entry.key == 'Menu') {
            // The banner button is proved on its own pixels (see there).
            await expectLater(tester, meetsGuideline(menuContrastGuideline));
          } else {
            await expectLater(tester, meetsGuideline(_contrastSkippingMapStub));
          }
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  }

  Future<void> pumpFullHome(WidgetTester tester, Size size) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          theme: moveraTheme().copyWith(
            visualDensity: VisualDensity.standard,
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
          home: const Home(),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // APPLEBAR 1.3, 2 stops: down -> full, one stop per fling.
    for (var n = 0; n < 1; n++) {
      final r = tester.getRect(
        find.byKey(const ValueKey('home-sheet-surface')),
      );
      await tester.flingFrom(
        Offset(r.left + 30, r.top + 40),
        const Offset(0, -80),
        2000,
      );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    expect(
      tester.getRect(find.byKey(const ValueKey('home-sheet-surface'))).top,
      closeTo(0, 0.5),
    );
  }

  Future<void> endFullHome(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('Home full @ 390x844: targets, labels and text contrast', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpFullHome(tester, const Size(390, 844));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(_contrastSkippingMapStub));
    } finally {
      semantics.dispose();
      await endFullHome(tester);
    }
  });

  // Same on main (992df805) at its old full stop: identical rects, same
  // 1.87:1 ratio; not caused by the 3 rests. Turns red once fixed.
  testWidgets('KNOWN DEFECT HOME-FULL-320-CONTRAST: full Home at 320x568 '
      'fails text contrast (est. CO2 label about half size)', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpFullHome(tester, const Size(320, 568));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      final result = await _contrastSkippingMapStub.evaluate(tester);
      expect(result.passed, isFalse, reason: 'fixed? remove the known defect');
      // Only the CO2 card's labels (since APPLEBAR 1.3 the fit reports its
      // "0.0 kg" value first; the same half-size card).
      final failing = _contrastFailures(result.reason);
      expect(failing, isNotEmpty);
      expect(failing, everyElement(isIn(_knownCo2Labels)), reason: '$failing');
    } finally {
      semantics.dispose();
      await endFullHome(tester);
    }
  });

  testWidgets('Home top actions and nav reach 48 x 48 on a phone', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (final label in ['Menu', 'Saved Places']) {
        final node = tester.getSemantics(find.bySemanticsLabel(label).first);
        final rect = _globalRect(node);
        expect(rect.width, greaterThanOrEqualTo(48), reason: label);
        expect(rect.height, greaterThanOrEqualTo(48), reason: label);
      }
      // Owner 2026-12-04: the 3rd tab reads one word; ACTIVITY-TAB
      // (owner 2026-12-08): old "Schedule" -> "Activity".
      for (final label in ['Home', 'Payment', 'Activity']) {
        // In the bar: since APPLEBAR 1.3 the Home / Work chips ("Home\nSet
        // Home") are on screen at the down stop too.
        final node = tester.getSemantics(
          find
              .descendant(
                of: find.byKey(const ValueKey('home-tab-bar-surface')),
                matching: find.bySemanticsLabel(RegExp('^$label\n')),
              )
              .first,
        );
        expect(_globalRect(node).height, greaterThanOrEqualTo(48));
      }
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
    }
  });

  // 793-PRICE (review 2026-12-12): the confirm sheet (Option A), sheet up,
  // with the new price line (bags, Try again, Pay in car, Confirm).
  // Owner 2026-12-23: on the look an airport keeps and on the new one.
  for (final (failed, look) in [
    (false, false),
    (true, false),
    (false, true),
    (true, true),
  ]) {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      final name =
          'Set pickup (Option A${look ? ', new look' : ''}, ${failed ? 'price failed' : 'new price'}) '
          '@ ${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('$name: targets ≥ 44, labelled', (tester) async {
        SetPickupPage.spotLook = look;
        addTearDown(() => SetPickupPage.spotLook = true);
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        CustomGoogleMap.debugStandIn = (_) => const ColoredBox(
          color: Color(0xFFECEEEF),
          child: SizedBox.expand(),
        );
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, __) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
                theme: moveraTheme().copyWith(
                  visualDensity: VisualDensity.standard,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
                home: SetPickupPage(
                  initialPosition: pickup,
                  initialAddress: 'Sergels torg 1',
                  destinationAddress: 'Odenplan 2',
                  destinationPosition: destination,
                  ride: const SetPickupRide(
                    rideId: 'movera',
                    name: 'Movera',
                    image: 'movera',
                    seats: 4,
                    etaMin: 5,
                    tripMinutes: 12,
                  ),
                  fare: const SetPickupFare(totalKr: 226),
                  payment: const SetPickupPayment(
                    brand: 'cash',
                    name: 'Cash',
                    detail: '',
                  ),
                  brandMark: (_) => const Icon(Icons.credit_card_rounded),
                  onChangePayment: () async => null,
                  onRequote: (_) async =>
                      failed ? null : const SetPickupFare(totalKr: 251),
                ),
              ),
            ),
          );
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final map = tester.widget<CustomGoogleMap>(
            find.byType(CustomGoogleMap),
          );
          map.onCameraMoveStarted!();
          map.onCameraMove!(
            const CameraPosition(target: LatLng(59.3340, 18.0686), zoom: 16),
          );
          map.onCameraIdle!();
          await tester.pump();
          await tester.pump();
          expect(
            find.byKey(
              ValueKey(
                failed ? 'set-pickup-price-failed' : 'set-pickup-confirm-price',
              ),
            ),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          // The bags, Try again, the pay row and Confirm must pass. Two
          // known defects of this page (793-PRICE, sent to the review):
          // SET-PICKUP-HANDLE (the sheet handle shared with the old sheet,
          // 88 x 16 with no label; 44 pt would move the sheet) and, at
          // 320 x 568, the pay row clipped by the sheet's scroll (its own
          // size is checked below).
          final handle = tester.getSize(
            find.byKey(const ValueKey('set-pickup-handle')),
          );
          if (look) {
            expect(handle.height, greaterThanOrEqualTo(44));
          } else {
            expect(handle, const Size(88, 16));
          }
          final pay = tester.getSize(
            find.byKey(const ValueKey('set-pickup-pay-row')),
          );
          // The new look's row is only to read (decision 237).
          expect(pay.height, greaterThanOrEqualTo(look ? 38 : 44));
          for (final guideline in [
            iOSTapTargetGuideline,
            labeledTapTargetGuideline,
          ]) {
            final result = await guideline.evaluate(tester);
            final failures = (result.reason ?? '')
                .split('SemanticsNode#')
                .skip(1)
                .toList();
            expect(
              failures.where(
                (f) =>
                    !f.contains(
                      'Rect.fromLTRB(${(size.width - 88) / 2 - 20}, '
                      '0.0, ${(size.width + 88) / 2 - 20}, 16.0), '
                      'actions: [tap])',
                    ) &&
                    // D-6 (picture Bs): the pay row's label now goes on
                    // with "Cash or card to the driver" and the profile.
                    !(size.width == 320 && f.contains('label: "Pay in car')),
              ),
              isEmpty,
              reason: result.reason,
            );
          }
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 9));
          debugDefaultTargetPlatformOverride = null;
          CustomGoogleMap.debugStandIn = null;
        }
      });
    }
  }
}

/// HOME-FULL-320-CONTRAST: the labels of the half-size CO2 card.
const _knownCo2Labels = {'est. CO₂ avoided', '0.0 kg'};

/// The labels of the nodes a contrast guideline reported.
List<String> _contrastFailures(String? reason) => [
  for (final m in RegExp(r'label: "([^"]*)"').allMatches(reason ?? ''))
    m.group(1)!,
];

/// The node's rect in logical screen pixels (its transforms applied).
Rect _globalRect(SemanticsNode node) {
  var rect = node.rect;
  for (SemanticsNode? n = node; n != null; n = n.parent) {
    final transform = n.transform;
    if (transform != null) {
      rect = MatrixUtils.transformRect(transform, rect);
    }
  }
  return rect;
}
