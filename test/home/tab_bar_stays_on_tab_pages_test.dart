import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_glass_bar.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_map_layer.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-04 (one still bar; Fable step 5): Payment and Account show
/// in Home's tab layer under the one bar. No route is pushed for a tab, the
/// bar never moves, Home never flashes between tabs, the lens moves once,
/// Home's map stays parked under a tab, and Back goes Home.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    CustomGoogleMap.debugMounted.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    CustomGoogleMap.debugMounted.clear();
  });

  // Step 4 constant: the bar at 390x844, no insets.
  const barRect = Rect.fromLTRB(51.42, 759.60, 338.58, 819.75);
  final barFinder = find.byKey(const ValueKey('home-tab-bar-surface'));

  late _Routes routes;

  Future<void> pumpHome(WidgetTester tester) async {
    // ACTIVITY-TAB: Rides is a deferred screen; load it now (a deferred
    // load does not finish inside the fake clock).
    await tester.runAsync(loadDeferredScreens);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    routes = _Routes();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          navigatorObservers: [routes],
          home: const Home(),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    routes.clear();
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  HomeGlassBar bar(WidgetTester tester) => tester.widget<HomeGlassBar>(
    find.byType(HomeGlassBar, skipOffstage: false),
  );
  int tab(WidgetTester tester) => bar(tester).selectedIndex;
  double lens(WidgetTester tester) => tester
      .state<HomeGlassBarState>(find.byType(HomeGlassBar, skipOffstage: false))
      .position;

  /// The tab layer's opacity (0 when it shows nothing).
  double layer(WidgetTester tester) {
    final fade = find.byKey(const ValueKey('home-tab-layer-fade'));
    if (fade.evaluate().isEmpty) return 0;
    return tester.widget<Opacity>(fade).opacity;
  }

  bool mapParked(WidgetTester tester) => tester
      .widget<HomeMapLayer>(find.byType(HomeMapLayer, skipOffstage: false))
      .parked
      .value;

  int maps() =>
      find.byType(CustomGoogleMap, skipOffstage: false).evaluate().length;

  void expectOneStillBar(WidgetTester tester, String where) {
    expect(find.byType(HomeGlassBar), findsOneWidget, reason: where);
    expect(barFinder, findsOneWidget, reason: where);
    final r = tester.getRect(barFinder);
    expect(r.left, closeTo(barRect.left, 0.06), reason: '$where $r');
    expect(r.top, closeTo(barRect.top, 0.06), reason: '$where $r');
    expect(r.right, closeTo(barRect.right, 0.06), reason: '$where $r');
    expect(r.bottom, closeTo(barRect.bottom, 0.06), reason: '$where $r');
  }

  Future<void> tapTab(WidgetTester tester, String label) =>
      tester.tap(find.text(label).last);

  /// Frames of 16 ms, checking [each] on every one.
  Future<void> frames(
    WidgetTester tester,
    int n, [
    void Function(int frame)? each,
  ]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      each?.call(i);
    }
  }

  testWidgets('one still bar and no routes: Home -> Payment -> Account -> '
      'Home', (tester) async {
    await pumpHome(tester);
    for (final (label, index) in [
      ('Payment', 1),
      ('Account', 3),
      ('Home', 0),
    ]) {
      await tapTab(tester, label);
      await tester.pump();
      expectOneStillBar(tester, '$label touch-up');
      await frames(tester, 30, (i) => expectOneStillBar(tester, '$label $i'));
      expect(tab(tester), index);
    }
    expect(routes.events, isEmpty, reason: 'no push or pop for a tab');
    await done(tester);
  });

  testWidgets('the layer shows within 100 ms of touch-up', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    var ms = 0;
    await tester.pump();
    while (layer(tester) == 0 && ms < 400) {
      await tester.pump(const Duration(milliseconds: 16));
      ms += 16;
    }
    expect(ms, lessThanOrEqualTo(100));
    await tester.pumpAndSettle();
    await done(tester);
  });

  testWidgets('Payment <-> Account: the layer is opaque on every frame (no '
      'Home flash)', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 30);
    for (final label in ['Account', 'Payment', 'Account']) {
      await tapTab(tester, label);
      await tester.pump();
      expect(layer(tester), 1, reason: '$label touch-up');
      await frames(tester, 30, (i) {
        expect(layer(tester), 1, reason: '$label frame $i');
      });
    }
    await done(tester);
  });

  // "New rider design" (film hem-jobb-and-tab): the new page comes out of a
  // soft blur, .34 s, and nothing is blurred once it is there.
  testWidgets('a page comes out of a soft blur: from Home and from another '
      'tab', (tester) async {
    (double, bool) soft(String name) {
      final fade = find.byKey(ValueKey('home-tab-layer-$name'));
      final blur = find.descendant(
        of: fade,
        matching: find.byType(ImageFiltered),
      );
      return (
        tester.widget<Opacity>(fade).opacity,
        tester.widget<ImageFiltered>(blur.first).enabled,
      );
    }

    await pumpHome(tester);
    for (final (label, name) in [('Payment', 'fade'), ('Account', 'turn')]) {
      await tapTab(tester, label);
      await tester.pump();
      var last = 0.0;
      await frames(tester, 20, (i) {
        final (seen, blurred) = soft(name);
        expect(seen, greaterThan(last), reason: '$label $i');
        expect(blurred, isTrue, reason: '$label $i');
        last = seen;
      });
      await frames(tester, 3);
      expect(soft(name), (1.0, false), reason: label);
    }
    await done(tester);
  });

  for (final (from, to) in [('Home', 'Payment'), ('Payment', 'Home')]) {
    testWidgets('$from -> $to: the lens moves once, steadily', (tester) async {
      await pumpHome(tester);
      if (from == 'Payment') {
        await tapTab(tester, 'Payment');
        await frames(tester, 40);
      }
      final start = lens(tester);
      final target = to == 'Home' ? 0.0 : 1.0;
      await tapTab(tester, to);
      final seen = <double>[lens(tester)];
      await tester.pump();
      await frames(tester, 40, (_) => seen.add(lens(tester)));
      expect(seen.last, target);
      expect((start - target).abs(), 1.0);
      // Steadily towards the target: never back towards the start by more
      // than the spring's small overshoot.
      final dir = (target - start).sign;
      var reversed = 0.0;
      for (var i = 1; i < seen.length; i++) {
        final step = (seen[i] - seen[i - 1]) * dir;
        if (step < 0) reversed += -step;
      }
      expect(reversed, lessThan(0.16), reason: 'positions $seen');
      await done(tester);
    });
  }

  testWidgets('M strict: Payment then Account 160 ms later', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await tester.pump();
    await frames(tester, 10);
    final mid = lens(tester);
    await tapTab(tester, 'Account');
    await tester.pump();
    final seen = <double>[];
    await frames(tester, 40, (_) => seen.add(lens(tester)));
    expect(tab(tester), 3);
    expect(routes.events, isEmpty);
    expect(seen.last, 3);
    expect(
      seen.reduce((a, b) => a < b ? a : b),
      greaterThanOrEqualTo(mid - 0.01),
      reason: 'never back through Home',
    );
    await done(tester);
  });

  testWidgets('one map across ten switches; parked under a tab, resumed on '
      'Home', (tester) async {
    await pumpHome(tester);
    expect(mapParked(tester), isFalse);
    var most = maps();
    for (var i = 0; i < 10; i++) {
      await tapTab(tester, i.isEven ? 'Payment' : 'Account');
      await tester.pump();
      await frames(tester, 20, (_) {
        if (maps() > most) most = maps();
      });
      expect(mapParked(tester), isTrue, reason: 'switch $i');
    }
    await tapTab(tester, 'Home');
    await tester.pump();
    await frames(tester, 40, (_) {
      if (maps() > most) most = maps();
    });
    expect(mapParked(tester), isFalse);
    expect(most, lessThanOrEqualTo(1));
    await done(tester);
  });

  testWidgets('Home is inert under a tab', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 30);
    expect(
      find.byKey(const ValueKey('home-where-to')).hitTestable(),
      findsNothing,
    );
    expect(find.bySemanticsLabel('Toggle home panel'), findsNothing);
    await done(tester);
  });

  for (final (name, page, back)
      in <(String, String, Future<void> Function(WidgetTester))>[
        (
          'the wallet arrow',
          'Payment',
          (t) => t.tap(find.byType(RiderBackMark).last),
        ),
        (
          'the Account arrow',
          'Account',
          (t) => t.tap(find.byType(RiderBackMark).last),
        ),
        ('Android back', 'Account', (t) => t.binding.handlePopRoute()),
      ]) {
    testWidgets('$name returns Home, Home still mounted', (tester) async {
      await pumpHome(tester);
      final homeElement = tester.element(find.byType(Home));
      await tapTab(tester, page);
      await frames(tester, 30);
      await back(tester);
      await tester.pump();
      await frames(tester, 30);
      expect(tab(tester), 0);
      expect(identical(tester.element(find.byType(Home)), homeElement), isTrue);
      expect(routes.events, isEmpty);
      await done(tester);
    });
  }

  testWidgets('a busy page over Account still holds Back', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Account');
    await frames(tester, 30);
    moveraNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const PopScope(canPop: false, child: Text('busy')),
      ),
    );
    await frames(tester, 30);
    await tester.binding.handlePopRoute();
    await frames(tester, 30);
    expect(find.text('busy'), findsOneWidget);
    expect(tab(tester), 3);
    await done(tester);
  });

  // ACTIVITY-TAB (owner 2026-12-08 "Yes, add Activity"): old Payment left
  // -> 3 and Account right -> 1 now land on Activity (2), one tab at a
  // time; + Activity left -> 3 and right -> 1 (the Rides inner tabs do not
  // swipe, so the swipe goes to the neighbour tab).
  for (final (start, dx, want) in [
    ('Payment', -300.0, 2),
    ('Account', 300.0, 2),
    ('Payment', 300.0, 0),
    ('Activity', -300.0, 3),
    ('Activity', 300.0, 1),
  ]) {
    testWidgets('content swipe ${dx < 0 ? 'left' : 'right'} on $start '
        'selects $want, lens moves once', (tester) async {
      await pumpHome(tester);
      await tapTab(tester, start);
      await frames(tester, 40);
      final from = lens(tester);
      await tester.flingFrom(const Offset(195, 400), Offset(dx, 0), 1500);
      final seen = <double>[];
      await tester.pump();
      await frames(tester, 40, (_) => seen.add(lens(tester)));
      expect(tab(tester), want);
      expect(seen.last, want.toDouble());
      final dir = (want - from).sign;
      var reversed = 0.0;
      for (var i = 1; i < seen.length; i++) {
        final step = (seen[i] - seen[i - 1]) * dir;
        if (step < 0) reversed += -step;
      }
      expect(reversed, lessThan(0.16), reason: 'positions $seen');
      expect(routes.events, isEmpty);
      await done(tester);
    });
  }

  testWidgets('a page pushed from Payment covers the bar; closing it '
      'returns to Payment, lens still, map parked', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 40);
    final before = lens(tester);
    moveraNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('sub')),
      ),
    );
    await frames(tester, 40);
    expect(barFinder.hitTestable(), findsNothing, reason: 'bar covered');
    moveraNavigatorKey.currentState!.pop();
    final seen = <double>[];
    await frames(tester, 40, (_) => seen.add(lens(tester)));
    expect(tab(tester), 1);
    expect(seen.every((p) => p == before), isTrue, reason: '$seen');
    expect(mapParked(tester), isTrue);
    await done(tester);
  });

  testWidgets('a notification page over Payment, closed: still Payment', (
    tester,
  ) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 40);
    expect(
      pushPageOnce(() => const Scaffold(body: Text('note')), '/note'),
      isTrue,
    );
    await frames(tester, 40);
    expect(find.text('note'), findsOneWidget);
    moveraNavigatorKey.currentState!.pop();
    await frames(tester, 40);
    expect(tab(tester), 1);
    expect(find.byType(WalletAndPaymentsScreen), findsOneWidget);
    await done(tester);
  });

  testWidgets('keyboard on Payment: white behind it, the page resizes', (
    tester,
  ) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 40);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await frames(tester, 10);
    // The wallet's own white Scaffold fills the screen behind the keyboard.
    final scaffold = find
        .descendant(
          of: find.byType(WalletAndPaymentsScreen),
          matching: find.byType(Scaffold),
        )
        .first;
    expect(tester.widget<Scaffold>(scaffold).backgroundColor, Colors.white);
    expect(tester.getRect(scaffold).bottom, 844);
    final wallet = tester.getRect(
      find
          .descendant(
            of: find.byType(WalletAndPaymentsScreen),
            matching: find.byType(SafeArea),
          )
          .first,
    );
    expect(wallet.bottom, lessThanOrEqualTo(844 - 300 + 0.5));
    tester.view.resetViewInsets();
    await frames(tester, 10);
    await done(tester);
  });

  testWidgets('each tab change bumps the epoch once and writes one '
      'breadcrumb', (tester) async {
    await pumpHome(tester);
    for (final (label, crumb) in [
      ('Payment', 'tab_payment'),
      ('Account', 'tab_account'),
      ('Home', 'home'),
    ]) {
      final epoch = moveraNavigationEpoch.value;
      final lastBefore = CrashBreadcrumbs.instance.items.lastOrNull;
      await tapTab(tester, label);
      await tester.pump();
      expect(moveraNavigationEpoch.value, epoch + 1, reason: label);
      // Exactly one new breadcrumb (the list is capped, so compare ends).
      final items = CrashBreadcrumbs.instance.items;
      expect(items.last.message, crumb, reason: label);
      if (lastBefore != null) {
        expect(identical(items[items.length - 2], lastBefore), isTrue);
      }
      await frames(tester, 30);
    }
    await done(tester);
  });

  // ACTIVITY-TAB (owner 2026-12-08): old "Schedule from Payment (bar)" ->
  // Schedule from Home's Later button (the bar has no Schedule tab now).
  testWidgets('Schedule from Home\'s Later: one push, no bar on that page', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('home-schedule-later')));
    await tester.pump();
    await frames(tester, 60);
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(routes.events.where((e) => e.startsWith('push')), hasLength(1));
    expect(barFinder.hitTestable(), findsNothing);
    await done(tester);
  });

  // ACTIVITY-TAB: new: Activity from Payment is a tab (no push, layer).
  testWidgets('Activity from Payment: lens 1 -> 2, no push, Rides in the '
      'layer under the bar', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Payment');
    await frames(tester, 40);
    await tapTab(tester, 'Activity');
    await tester.pump();
    await frames(tester, 40, (_) => expect(layer(tester), 1));
    expect(tab(tester), 2);
    expect(lens(tester), 2);
    expect(find.byType(RideHistory), findsOneWidget);
    expect(routes.events, isEmpty);
    expectOneStillBar(tester, 'Activity');
    await done(tester);
  });

  testWidgets('Account page shows in the layer', (tester) async {
    await pumpHome(tester);
    await tapTab(tester, 'Account');
    await frames(tester, 30);
    expect(find.byType(AccountHomePage), findsOneWidget);
    await done(tester);
  });

  // Fable step 6 (condition R): the Home sheet swipe goes through the tab
  // state, like the bar.
  testWidgets('a left swipe on the Home sheet selects Payment: lens 0 -> 1 '
      'once, layer fades in, no push', (tester) async {
    await pumpHome(tester);
    final card = tester.getCenter(find.byKey(const ValueKey('home-where-to')));
    await tester.flingFrom(card, const Offset(-300, 0), 1500);
    final seen = <double>[];
    final layers = <double>[];
    await tester.pump();
    await frames(tester, 40, (_) {
      seen.add(lens(tester));
      layers.add(layer(tester));
    });
    expect(tab(tester), 1);
    expect(seen.last, 1);
    var reversed = 0.0;
    for (var i = 1; i < seen.length; i++) {
      final step = seen[i] - seen[i - 1];
      if (step < 0) reversed += -step;
    }
    expect(reversed, lessThan(0.16), reason: 'positions $seen');
    expect(layers.first, lessThan(1), reason: 'the layer fades in');
    expect(layers.last, 1);
    expect(routes.events, isEmpty);
    await done(tester);
  });

  testWidgets('a right swipe on the Home sheet does nothing', (tester) async {
    await pumpHome(tester);
    final card = tester.getCenter(find.byKey(const ValueKey('home-where-to')));
    await tester.flingFrom(card, const Offset(300, 0), 1500);
    await tester.pump();
    await frames(tester, 40);
    expect(tab(tester), 0);
    expect(lens(tester), 0);
    expect(routes.events, isEmpty);
    await done(tester);
  });

  // Fable step 8 (condition H). ACTIVITY-TAB (owner 2026-12-08): old
  // "Schedule from Payment (bar)" -> Schedule from Home's Later button: its
  // own page, no bar, map parked meanwhile; closing lands on Home with no
  // lens animation and the map resumed.
  testWidgets('Schedule from Later: one push, no bar; closing lands on Home '
      'with no lens animation, map parked meanwhile and resumed after', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('home-schedule-later')));
    final seen = <double>[lens(tester)];
    var most = maps();
    await tester.pump();
    await frames(tester, 60, (_) {
      if (find.byType(RoutePickerPage).evaluate().isEmpty) {
        seen.add(lens(tester));
      }
      if (maps() > most) most = maps();
    });
    expect(find.byType(RoutePickerPage), findsOneWidget);
    expect(routes.events.where((e) => e.startsWith('push')), hasLength(1));
    expect(barFinder.hitTestable(), findsNothing, reason: 'no bar on it');
    expect(seen.every((p) => p == 0), isTrue, reason: 'lens $seen');
    expect(mapParked(tester), isTrue, reason: 'parked while Schedule shows');

    await moveraNavigatorKey.currentState!.maybePop();
    final after = <double>[];
    final shown = <int>[];
    await tester.pump();
    await frames(tester, 60, (_) {
      after.add(lens(tester));
      shown.add(tab(tester));
      if (maps() > most) most = maps();
    });
    expect(find.byType(RoutePickerPage), findsNothing);
    expect(shown.every((t) => t == 0), isTrue, reason: 'tab $shown');
    expect(after.every((p) => p == 0), isTrue, reason: 'lens $after');
    expect(mapParked(tester), isFalse, reason: 'map resumed on Home');
    expect(most, lessThanOrEqualTo(1));
    await done(tester);
  });

  testWidgets('Schedule from Later with Book later off: notice, lens and '
      'tab stay on Home', (tester) async {
    Home.debugBookLaterAvailable = false;
    addTearDown(() => Home.debugBookLaterAvailable = null);
    await pumpHome(tester);
    await tester.tap(find.byKey(const ValueKey('home-schedule-later')));
    await tester.pump();
    expect(
      find.text(
        "Booking for later isn't available yet, so nothing was booked.",
      ),
      findsOneWidget,
    );
    await frames(tester, 60, (_) {
      expect(lens(tester), 0);
      expect(tab(tester), 0);
    });
    expect(routes.events, isEmpty);
    await done(tester);
  });

  // Fable step 9: the bar steps aside for the keyboard (Home's Scaffold no
  // longer resizes, and the iOS keyboard is translucent).
  double barOpacity(WidgetTester tester) {
    final f = find.ancestor(
      of: barFinder,
      matching: find.byType(AnimatedOpacity),
    );
    if (f.evaluate().isEmpty) return 1;
    return tester.renderObject<RenderAnimatedOpacity>(f.first).opacity.value;
  }

  bool barInSemantics(WidgetTester tester) => !find
      .ancestor(of: barFinder, matching: find.byType(ExcludeSemantics))
      .evaluate()
      .any((e) => (e.widget as ExcludeSemantics).excluding);

  for (final reduce in [false, true]) {
    testWidgets('keyboard on Payment${reduce ? ' (reduce motion)' : ''}: the '
        'bar fades out ${reduce ? 'at once' : 'within 120 ms'}, takes no '
        'taps, leaves semantics, never moves, and comes back', (tester) async {
      if (reduce) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      await pumpHome(tester);
      await tapTab(tester, 'Payment');
      await frames(tester, 40);
      expect(barOpacity(tester), 1);
      expect(barInSemantics(tester), isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      var ms = 0;
      while (barOpacity(tester) > 0 && ms < 400) {
        await tester.pump(const Duration(milliseconds: 16));
        ms += 16;
        expectOneStillBar(tester, 'hiding $ms');
      }
      expect(ms, lessThanOrEqualTo(reduce ? 0 : 128));
      expect(barFinder.hitTestable(), findsNothing);
      expect(barInSemantics(tester), isFalse);
      // The page uses the full height above the keyboard.
      expect(
        tester
            .getRect(find.byKey(const ValueKey('rider-tab-page-content-end')))
            .bottom,
        844,
      );
      tester.view.resetViewInsets();
      await tester.pump();
      ms = 0;
      while (barOpacity(tester) < 1 && ms < 400) {
        await tester.pump(const Duration(milliseconds: 16));
        ms += 16;
        expectOneStillBar(tester, 'showing $ms');
      }
      expect(ms, lessThanOrEqualTo(reduce ? 0 : 128));
      expect(barFinder.hitTestable(), findsOneWidget);
      expect(barInSemantics(tester), isTrue);
      await done(tester);
    });
  }
}

class _Routes extends NavigatorObserver {
  final List<String> events = [];
  void clear() => events.clear();
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      events.add('push ${route.settings.name}');
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      events.add('pop ${route.settings.name}');
}
