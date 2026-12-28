// Owner 2026-12-23 (decision 293, picture search-top/full.png): no X at the
// top left of the search screen. Cancelling is behind the three points of
// the ride card, in every state of the search.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';

class _Realtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() => c.close();
}

/// The mock server; [offer] gives the "Switch to" card, [offline] nothing.
class _Server extends http.BaseClient {
  final inner = InProcessMockClient();
  bool offer = false;
  bool offline = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw http.ClientException('offline');
    if (offer && request.url.path.endsWith('/upgrade-quote')) {
      final until = DateTime.now().toUtc().add(const Duration(minutes: 5));
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'kind': 'category',
              'tripId': 'top',
              'fromCategoryId': 'economy',
              'toCategoryId': 'priority',
              'upgradeQuoteId': 'qte_1',
              'fare': {'amountMinor': 33900, 'currency': 'SEK'},
              'difference': {'amountMinor': 8000, 'currency': 'SEK'},
              'etaMinutes': 4,
              'expiresAt': until.toIso8601String(),
              'validitySeconds': 300,
              'popup': {'seconds': 25, 'sound': false},
            }),
          ),
        ),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    return inner.send(request);
  }
}

final _menu = find.byKey(const ValueKey('search-more-menu'));
final _cancel = find.byKey(const ValueKey('ride-details-cancel'));
final _asked = find.byKey(const ValueKey('cancel-ride-confirm'));

void main() {
  setUpAll(loadRealFonts);
  late _Server server;
  late _Realtime live;
  late FindingDriverController match;
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    server = _Server();
    live = _Realtime();
  });
  tearDown(() {
    live.dispose();
    RiderModeration.current.value = RiderModeration.none;
    AppScope.instance.ride.bookedPaymentMethodId = null;
  });

  Future<void> frames(WidgetTester t, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester t, {
    Size size = const Size(402, 874),
    double text = 1,
    bool staging = false,
  }) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    server.inner.rides['top'] = {'id': 'top', 'status': 'findingDriver'};
    AppScope.instance.ride
      ..rideId = 'top'
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..bookedPaymentMethodId = 'cash';
    final api = staging
        ? ApiClient(
            client: server,
            env: const AppEnv(
              flavor: AppFlavor.staging,
              apiBaseUrl: 'https://api.example.test',
            ),
          )
        : ApiClient(client: server);
    match = FindingDriverController(realtime: live, api: api);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale(L10n.current.localeName),
          home: const Scaffold(),
        ),
      ),
    );
    unawaited(
      nav.currentState!.push(
        RideStageTransition<void>(
          FindingDrivers(
            pickupAddress: 'Klockarvägen 37, 151 62 Södertälje',
            destinationAddress: 'Arlanda Airport',
            pickupPosition: const LatLng(59.33, 18.059),
            destinationPosition: const LatLng(59.6519, 17.9186),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Pay in car',
            paymentMethodId: 'cash',
            realtime: live,
            controller: match,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      ),
    );
    await frames(t);
  }

  Future<void> leave(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 9));
  }

  RideRealtimeEvent step(String kind) => RideRealtimeEvent(
    tripId: 'top',
    status: RideStatus.findingDriver,
    sequence: 0,
    payload: {
      wholeProjectionKey: true,
      searchStepKey: {'id': 's', 'kind': kind, 'message': 'A message'},
    },
  );

  void noX() {
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is MoveraIconButton && w.label == L10n.current.cancelRequest,
      ),
      findsNothing,
    );
  }

  /// Swipes as a rider does until [what] can be touched, [up] or down.
  Future<int> swipeTo(WidgetTester t, Finder what, {bool up = true}) async {
    final size = t.view.physicalSize;
    bool seen() {
      if (what.hitTestable().evaluate().isEmpty) return false;
      final box = t.getRect(what);
      return box.top >= 0 && box.bottom <= size.height;
    }

    for (var i = 0; i < 40; i++) {
      if (seen()) return i;
      await t.dragFrom(
        Offset(size.width / 2, size.height * (up ? .8 : .5)),
        Offset(0, size.height * (up ? -.17 : .17)),
      );
      await frames(t, 5);
    }
    fail('$what is never reached');
  }

  /// The three points, "Cancel trip", and the question comes.
  Future<int> cancels(WidgetTester t, {bool up = true}) async {
    final swipes = await swipeTo(t, _menu, up: up);
    await t.tap(_menu);
    await frames(t);
    await swipeTo(t, _cancel);
    await t.tap(_cancel);
    await frames(t);
    await swipeTo(t, _asked);
    return swipes;
  }

  for (final (size, text) in const [
    (Size(402, 874), 1.0),
    (Size(320, 568), 1.0),
    (Size(320, 568), 3.12),
    (Size(402, 874), 3.12),
  ]) {
    for (final lang in ['en', 'sv', 'fr']) {
      testWidgets('$size text $text $lang: no X, Cancel by the three points', (
        t,
      ) async {
        L10n.use(lang);
        var swipes = 0;
        // Old overflows of other texts at 3.12 are not this test's.
        final other = await collectFlutterErrors(() async {
          await open(t, size: size, text: text);
          noX();
          swipes = await cancels(t);
        });
        if (text == 1) expect(other, isEmpty);
        // ignore: avoid_print
        print('REACH $size $text $lang: $swipes short swipes');
        if (text == 1 && size.width == 402) expect(swipes, 0);
        await leave(t);
      });
    }
  }

  final states = <String, Future<void> Function(WidgetTester)>{
    'late search': (t) async {
      match.debugAdvance(600);
      await frames(t);
      expect(
        find.byKey(const ValueKey('late-search-cancel')).hitTestable(),
        findsOneWidget,
      );
    },
    'the server asks to keep waiting': (t) async {
      live.c.add(step('keep_waiting'));
      await frames(t, 12);
      expect(match.searchStep, isNotNull);
    },
    'another price': (t) async {
      match.adoptRouteChange(match.ownershipSnapshot!.copyWith(price: 310));
      match.debugAdvance(1);
      await frames(t);
    },
    'offline': (t) async {
      server.offline = true;
      await frames(t, 30);
    },
    'the add money row': (t) async {
      match.debugAdvance(70);
      await frames(t, 12);
      expect(match.showPriceBump, isTrue);
    },
    'a blocked rider': (t) async {
      RiderModeration.current.value = const RiderModeration(
        level: ModerationLevel.banned,
      );
      await frames(t);
    },
  };
  for (final MapEntry(key: name, value: make) in states.entries) {
    for (final size in const [Size(402, 874), Size(320, 568)]) {
      testWidgets('$name, $size: no X, Cancel is reached', (t) async {
        await open(t, size: size);
        await make(t);
        noX();
        await cancels(t);
        await leave(t);
      });
    }
  }

  testWidgets('the sheet up: the arrow alone at the left, the row as high as '
      'before; the card scrolled away comes back', (t) async {
    await open(t, size: const Size(320, 568));
    final safety = t.getRect(find.byKey(const ValueKey('trip-safety-button')));
    expect(safety.top, 8);
    expect(safety.height, 48);
    final arrow = find.byIcon(Icons.keyboard_arrow_down_rounded);
    for (var i = 0; i < 16; i++) {
      await t.dragFrom(const Offset(160, 450), const Offset(0, -110));
      await frames(t, 4);
    }
    final button = t.getRect(
      find.ancestor(of: arrow, matching: find.byType(MoveraIconButton)).first,
    );
    expect(button, const Rect.fromLTWH(12, 8, 48, 48));
    noX();
    expect(_menu.hitTestable(), findsNothing, reason: 'scrolled away');
    await cancels(t, up: false);
    await leave(t);
  });

  Future<void> offerCard(WidgetTester t) async {
    server.offer = true;
    await open(t, staging: true);
    live.c.add(step('no_driver_nearby'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.byKey(const ValueKey('upgrade-popup')), findsOneWidget);
    expect(_menu.hitTestable(), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is MoveraIconButton && w.icon == Icons.close_rounded,
      ),
      findsNothing,
    );
  }

  testWidgets('the offer card: its own x brings the three points back', (
    t,
  ) async {
    await offerCard(t);
    await t.tap(find.byKey(const ValueKey('upgrade-popup-close')));
    await frames(t, 12);
    await cancels(t);
    await leave(t);
  });

  testWidgets('the offer card: gone by itself after its seconds, and the '
      'three points are back', (t) async {
    await offerCard(t);
    for (var i = 0; i < 26; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await frames(t, 12);
    expect(find.byKey(const ValueKey('upgrade-popup')), findsNothing);
    await cancels(t);
    await leave(t);
  });

  for (final offer in [false, true]) {
    testWidgets('Android back asks at once, offer card: $offer', (t) async {
      offer ? await offerCard(t) : await open(t);
      await t.binding.handlePopRoute();
      await frames(t, 12);
      expect(_asked, findsOneWidget);
      await leave(t);
    });
  }

  testWidgets('a screen reader: "Ride menu" and "Cancel trip" are buttons', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await open(t);
    expect(find.bySemanticsLabel('Cancel request'), findsNothing);
    final menu = t.getSemantics(find.bySemanticsLabel('Ride menu'));
    expect(menu.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(menu.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    t.semantics.tap(find.semantics.byLabel('Ride menu'));
    await frames(t);
    t.semantics.tap(find.semantics.byLabel('Cancel trip'));
    await frames(t);
    expect(_asked, findsOneWidget);
    semantics.dispose();
    await leave(t);
  });
}
