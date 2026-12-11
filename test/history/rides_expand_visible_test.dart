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
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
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

  /// The Activity tab on Home's tab layer, with the tab in the test's hand.
  Future<ValueNotifier<int>> pumpLayer(WidgetTester t) async {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tab = ValueNotifier<int>(HomeTabs.home);
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Stack(
            children: [
              HomeTabLayer(
                tab: tab,
                onSelect: (_) {},
                pageFor: (_) => RideHistory(
                  reservations: ReservationController(
                    store: LocalReservationRepository(
                      storage: MemoryReservationStorage(),
                    ),
                  ),
                  onDemandReader: () async => [...completedRides],
                  receiptLoader: (_) async => null,
                  pathLoader: sketchPath,
                  summaryLoader: sketchSummary,
                  initialTab: 1,
                  showBackButton: false,
                  expandableCards: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tab;
  }

  /// Whether the tab layer's interceptor (around the page) intercepts now.
  bool layerIntercepts(WidgetTester t) => t
      .widgetList<PointerInterceptor>(
        find.descendant(
          of: find.byType(HomeTabLayer),
          matching: find.byType(PointerInterceptor),
        ),
      )
      .first
      .intercepting;

  testWidgets('the tab layer intercepts while it fades (Home -> tab, tab -> '
      'Home), not once the tab covers Home', (t) async {
    final tab = await pumpLayer(t);
    tab.value = HomeTabs.activity;
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(layerIntercepts(t), isTrue, reason: 'fading in');
    await t.pumpAndSettle();
    expect(layerIntercepts(t), isFalse, reason: 'the tab covers Home');
    tab.value = HomeTabs.home;
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(layerIntercepts(t), isTrue, reason: 'fading out');
    // Back to the tab mid-fade: intercepts until it covers Home again.
    tab.value = HomeTabs.activity;
    await t.pump();
    expect(layerIntercepts(t), isTrue, reason: 'fading in again');
    await t.pumpAndSettle();
    expect(layerIntercepts(t), isFalse);
  });

  testWidgets('the page keeps its state when the interceptor turns on and '
      'off: the card toggle and the scroll offset', (t) async {
    // As on iOS: an intercepting PointerInterceptor wraps its child in a
    // Stack over a (here plain) native view, so turning it on or off
    // changes the tree around the tab pages.
    final previous = PointerInterceptorPlatform.instance;
    PointerInterceptorPlatform.instance = _IosLikeInterceptor();
    addTearDown(() => PointerInterceptorPlatform.instance = previous);
    final tab = await pumpLayer(t);
    tab.value = HomeTabs.activity;
    await t.pumpAndSettle();
    final first = completedRides.first.reservationId;
    // Close the first (open) card, then scroll the list a little.
    await t.tap(find.byKey(ValueKey('ride-card-chevron-$first')));
    await t.pumpAndSettle();
    expect(find.byKey(ValueKey('ride-card-rebook-$first')), findsNothing);
    final list = find.byType(Scrollable).last;
    await t.drag(list, const Offset(0, -60));
    await t.pumpAndSettle();
    final offset = t.state<ScrollableState>(list).position.pixels;
    expect(offset, greaterThan(0));
    // Towards Home (the interceptor turns on), then back (it turns off).
    tab.value = HomeTabs.home;
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(layerIntercepts(t), isTrue);
    tab.value = HomeTabs.activity;
    await t.pumpAndSettle();
    expect(layerIntercepts(t), isFalse);
    expect(
      find.byKey(ValueKey('ride-card-rebook-$first')),
      findsNothing,
      reason: 'the card is still closed',
    );
    expect(
      t.state<ScrollableState>(find.byType(Scrollable).last).position.pixels,
      offset,
      reason: 'the list kept its place',
    );
  });
}

/// The iOS plugin's shape (pointer_interceptor_ios): a Stack with the
/// native view under the child; a plain box stands in for the UiKitView.
class _IosLikeInterceptor extends PointerInterceptorPlatform {
  @override
  Widget buildWidget({required Widget child, bool debug = false, Key? key}) =>
      Stack(
        key: key,
        alignment: Alignment.center,
        children: [
          const Positioned.fill(child: ColoredBox(color: Color(0x00000000))),
          child,
        ],
      );
}
