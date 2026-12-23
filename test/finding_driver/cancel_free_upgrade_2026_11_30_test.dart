import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/sound/app_tones.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/late_cancel_question.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import '../fixtures/open_cancel_via_menu.dart';
import '../fixtures/fake_maps_platform.dart';
import '../fixtures/logo_probe.dart';
import '../ride_selection/real_fonts.dart';

/// Bug 2026-11-30 (owner "Yes, fix both"; Rules
/// audits/cancel-free-bug-2026-11-30.md) and owner 2026-11-30 "Also can show
/// at any Time when try to cancel":
/// 1. "Cancel free" ends in the normal free cancel, never in "Your answer did
///    not reach Movera". Decision 239 (owner 2026-12-23: "must second approve
///    to cancel show the popup"): it asks first, and its yes is that cancel.
/// 2. Pay in the car is read from the method id, not the label ("Pay in
///    car"), so the cancel sheet asks for the upgrade at once
///    (`context: cancel_sheet`) and shows the card.
class _Tones implements TonePlayer {
  final played = <String>[];
  @override
  Future<void> playOnce(String asset) async => played.add(asset);
  @override
  Future<void> loop(String asset) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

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

/// Answers keep-waiting (409, the server's "no question") and upgrade-quote
/// itself; everything else goes to the in-process mock.
class _Server extends http.BaseClient {
  _Server(this.inner);
  final InProcessMockClient inner;
  final calls = <String>[];
  final bodies = <String, String>{};
  final quoteBodies = <String>[];

  /// v0.18.191 popup: the in-search ask (no context) is answered too.
  bool timedOffer = false;

  /// No offer at all for this ride.
  bool noOffer = false;
  Duration validFor = const Duration(seconds: 30);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    calls.add('${request.method} $path');
    if (request is http.Request) bodies[path] = request.body;
    if (path.endsWith('/upgrade-quote')) quoteBodies.add(bodies[path]!);
    if (path.endsWith('/keep-waiting')) {
      return _json(409, {
        'code': 'invalid_transition',
        'message': 'There is no question to answer now.',
      });
    }
    if (path.endsWith('/upgrade-quote')) {
      if (noOffer) {
        return _json(409, {'code': 'conflict', 'reason': 'no_upgrade'});
      }
      // As the server: before the upgrade step only the cancel sheet's ask
      // is offered.
      if (!bodies[path]!.contains('cancel_sheet') && !timedOffer) {
        return _json(409, {
          'code': 'conflict',
          'reason': 'upgrade_not_yet',
          'retryAfterSeconds': 100,
        });
      }
      final now = DateTime.now().toUtc();
      return _json(200, {
        'kind': 'category',
        'tripId': 'trp',
        'fromCategoryId': 'economy',
        'toCategoryId': 'priority',
        'upgradeQuoteId': 'qte_1',
        'fare': {'amountMinor': 33900, 'currency': 'SEK'},
        'difference': {'amountMinor': 8000, 'currency': 'SEK'},
        'etaMinutes': 4,
        'expiresAt': now.add(validFor).toIso8601String(),
        'validitySeconds': 30,
        if (!bodies[path]!.contains('cancel_sheet'))
          'popup': {'seconds': 25, 'sound': true},
      });
    }
    return inner.send(request);
  }

  static http.StreamedResponse _json(int status, Object body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late InProcessMockClient mock;
  late _Server server;
  late _Realtime realtime;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    mock = InProcessMockClient();
    server = _Server(mock);
    realtime = _Realtime();
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  });
  tearDown(() {
    realtime.dispose();
    AppScope.instance.ride.bookedPaymentMethodId = null;
  });

  Future<void> openFinding(
    WidgetTester tester,
    String rideId, {
    required ApiClient api,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    mock.rides[rideId] = {'id': rideId, 'status': 'findingDriver'};
    AppScope.instance.ride
      ..rideId = rideId
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      // The booking stored the method id; the screen gets only the label.
      ..bookedPaymentMethodId = 'cash';
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Center(child: Text('cf-home'))),
        ),
      ),
    );
    nav.currentState!.push(
      RideStageTransition(
        FindingDrivers(
          pickupAddress: 'Sergels torg',
          destinationAddress: 'Medborgarplatsen',
          pickupPosition: const LatLng(59.3326, 18.0649),
          destinationPosition: const LatLng(59.3143, 18.0735),
          rideType: 'Movera',
          price: 259,
          // The real label the owner saw (bug 2): not the id.
          paymentMethod: 'Pay in car',
          realtime: realtime,
          controller: FindingDriverController(realtime: realtime, api: api),
        ),
        settings: const RouteSettings(name: AppRoutes.findingDriver),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    realtime.c.add(
      RideRealtimeEvent(
        tripId: rideId,
        status: RideStatus.findingDriver,
        sequence: 0,
        payload: {
          wholeProjectionKey: true,
          searchStepKey: {
            'id': 'nd',
            'kind': 'no_driver_nearby',
            'message': 'No driver nearby',
          },
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Cancel free: asks first, then the normal cancel; the step is '
      'not answered, no "did not reach Movera"', (tester) async {
    await openFinding(tester, 'cf-1', api: ApiClient(client: server));
    expect(
      FindingDriverController.active!.searchStep?.kind,
      'no_driver_nearby',
    );
    final stop = find.byKey(
      // Decision 96: the step's "Cancel free" is the plain word Cancel
      // beside the late heading.
      const ValueKey('late-search-cancel'),
      skipOffstage: false,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(stop);
    await tester.pump();
    await tester.tap(stop);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(server.calls.any((c) => c.endsWith('/cancel')), isFalse);
    await tester.tap(find.byKey(const ValueKey('late-cancel-yes')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(server.calls.any((c) => c.endsWith('/keep-waiting')), isFalse);
    expect(server.calls.any((c) => c.endsWith('/cf-1/cancel')), isTrue);
    expect(
      find.text('Your answer did not reach Movera. Try again.'),
      findsNothing,
    );
  });

  testWidgets('upgrade: "Pay in car" (label) with method id cash asks for '
      'the offer when the cancel sheet opens and shows the card', (
    tester,
  ) async {
    const staging = AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    );
    await openFinding(
      tester,
      'cf-2',
      api: ApiClient(client: server, env: staging),
    );
    await openCancelViaMenu(tester);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final quote = server.calls.where((c) => c.endsWith('/upgrade-quote'));
    expect(quote, isNotEmpty);
    expect(server.quoteBodies.any((b) => b.contains('cancel_sheet')), isTrue);
    // Decision 302: the offer's words in the box over the reasons.
    expect(find.text('Faster pickup with Priority'), findsOneWidget);
  });

  // Decision 246 (owner 2026-12-23: "I want you to add like switch to
  // priority"; late-cancel-question-2-2026-12-23.png): today's upgrade offer
  // as one line in the small cancel question of a long search.
  group('the small cancel question', () {
    setUpAll(loadRealFonts);
    late GoogleMapsFlutterPlatform maps;
    setUp(() {
      maps = GoogleMapsFlutterPlatform.instance;
      GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
      CustomGoogleMap.debugWaitForMaps = false;
    });
    tearDown(() {
      GoogleMapsFlutterPlatform.instance = maps;
      CustomGoogleMap.debugWaitForMaps = null;
    });

    /// For the eye: build/late_search/[name].png.
    Future<void> picture(WidgetTester tester, String name) async {
      final view = tester.binding.renderViews.first;
      final layer = view.debugLayer! as OffsetLayer;
      await tester.runAsync(() async {
        final image = await layer.toImage(Offset.zero & view.size);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('build/late_search/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    final offer = find.byKey(const ValueKey('late-cancel-offer'));
    final yes = find.byKey(const ValueKey('late-cancel-yes'));
    Future<void> ask(WidgetTester tester, String id) async {
      const staging = AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      );
      await openFinding(
        tester,
        id,
        api: ApiClient(client: server, env: staging),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('late-search-cancel')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(LateCancelQuestion), findsOneWidget);
      expect(server.calls.where((c) => c.endsWith('/cancel')), isEmpty);
    }

    testWidgets('with an offer: the line, the server\'s amounts, no '
        'countdown; Switch closes the question and opens today\'s switch', (
      tester,
    ) async {
      await ask(tester, 'cq-1');
      expect(offer, findsOneWidget);
      for (final text in [
        'Switch to Priority',
        '+80,00 kr · faster pickup',
        'New price 339,00 kr',
        'Switch',
      ]) {
        expect(
          find.descendant(of: offer, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.textContaining('0:'), findsNothing);
      expect(tester.getSize(offer).height, closeTo(88, 1));
      await picture(tester, 'question_offer');
      expect(server.quoteBodies.last, contains('cancel_sheet'));
      await tester.tap(find.byKey(const ValueKey('late-cancel-switch')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(LateCancelQuestion), findsNothing);
      expect(find.text('Switch to Priority?'), findsOneWidget);
      expect(server.calls.where((c) => c.endsWith('/cancel')), isEmpty);
      expect(server.calls.where((c) => c.endsWith('/upgrade')), isEmpty);
    });

    testWidgets('without an offer: no line', (tester) async {
      server.noOffer = true;
      await ask(tester, 'cq-2');
      expect(offer, findsNothing);
      expect(find.text('Switch'), findsNothing);
      expect(yes, findsOneWidget);
    });

    testWidgets('the offer runs out while the question is open: the line '
        'goes, the buttons stay where they are', (tester) async {
      server.validFor = const Duration(seconds: 2);
      await ask(tester, 'cq-3');
      expect(offer, findsOneWidget);
      final before = tester.getRect(yes);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2100)),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(offer, findsNothing);
      expect(find.byType(LateCancelQuestion), findsOneWidget);
      expect(tester.getRect(yes), before);
      expect(server.calls.where((c) => c.endsWith('/cancel')), isEmpty);
    });

    testWidgets('a blocked rider: the line goes', (tester) async {
      addTearDown(() => RiderModeration.current.value = RiderModeration.none);
      await ask(tester, 'cq-4');
      expect(offer, findsOneWidget);
      RiderModeration.current.value = const RiderModeration(
        level: ModerationLevel.banned,
      );
      await tester.pump();
      expect(offer, findsNothing);
      expect(yes, findsOneWidget);
    });
  });

  testWidgets('v0.18.191 popup (owner mockup v3 "Yes, build"): the floating '
      'card shows once with 0:25, one sound, and closes by itself', (
    tester,
  ) async {
    final tones = _Tones();
    AppTones.debugCreate = () => tones;
    addTearDown(() {
      AppTones.debugCreate = null;
      AppTones.debugReset();
    });
    server.timedOffer = true;
    const staging = AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    );
    await openFinding(
      tester,
      'cf-3',
      api: ApiClient(client: server, env: staging),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final popup = find.byKey(const ValueKey('upgrade-popup'));
    expect(popup, findsOneWidget);
    expect(
      find.descendant(of: popup, matching: find.textContaining('0:2')),
      findsOneWidget,
    );
    expect(tones.played, [AppTones.upgradeOffer]);
    for (var i = 0; i < 27; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(popup, findsNothing);
    // Once per search: a later price does not bring it back or ring again.
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(popup, findsNothing);
    expect(tones.played.length, 1);
  });

  testWidgets('bug 2026-11-30: the popup is the top layer, fully visible '
      'above the searching sheet (iPhone 15, bottom inset 34)', (tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    AppTones.debugCreate = _Tones.new;
    addTearDown(() {
      AppTones.debugCreate = null;
      AppTones.debugReset();
    });
    server.timedOffer = true;
    const staging = AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    );
    await openFinding(
      tester,
      'cf-4',
      api: ApiClient(client: server, env: staging),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final popup = find.byKey(const ValueKey('upgrade-popup'));
    expect(popup, findsOneWidget);
    Rect sheetBox() => tester.getRect(
      find
          .descendant(of: find.byType(Sheet), matching: find.byType(SizedBox))
          .first,
    );
    final rect = tester.getRect(popup);
    // Fully visible on the screen, below the status bar, above the inset.
    expect(rect.top, greaterThanOrEqualTo(59));
    expect(rect.bottom, lessThanOrEqualTo(852 - 34));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(393));
    // Owner 2026-11-30: the sheet slid down off the screen.
    await tester.pump(const Duration(milliseconds: 600));
    expect(sheetBox().top, greaterThanOrEqualTo(852));
    // Top layer: a tap on Switch reaches the popup, nothing is over it.
    final sw = find.descendant(of: popup, matching: find.text('Switch'));
    final hit = tester.hitTestOnBinding(tester.getCenter(sw));
    final popupBox = tester.renderObject(popup);
    expect(hit.path.any((e) => identical(e.target, popupBox)), isTrue);
    // X: the popup closes and the sheet comes back up.
    await tester.tap(find.byKey(const ValueKey('upgrade-popup-close')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(popup, findsNothing);
    // Back on its low stop (owner reference 2026-12-04: 34 % of the screen).
    expect(sheetBox().top, lessThanOrEqualTo(852 - 852 * 0.34 + 1));
  });

  Future<void> staged(WidgetTester tester, String id) async {
    AppTones.debugCreate = _Tones.new;
    addTearDown(() {
      AppTones.debugCreate = null;
      AppTones.debugReset();
    });
    server.timedOffer = true;
    const staging = AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    );
    await openFinding(
      tester,
      id,
      api: ApiClient(client: server, env: staging),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('point 18: while the popup comes and goes the Google logo '
      'stands on what covers the map', (tester) async {
    final previous = GoogleMapsFlutterPlatform.instance;
    final maps = FakeMapsPlatform();
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = false;
    addTearDown(() {
      GoogleMapsFlutterPlatform.instance = previous;
      CustomGoogleMap.debugWaitForMaps = null;
    });
    await staged(tester, 'cf-18');
    final probe = LogoProbe(tester, maps);
    final popup = find.byKey(const ValueKey('upgrade-popup'));
    expect(popup, findsOneWidget);
    final covers = find.byWidgetPredicate(
      (w) =>
          w.key == const ValueKey('upgrade-popup') ||
          w.key == const ValueKey('finding-sheet-card'),
    );
    expect(await probe.worst(covers, 40), closeTo(0, 1), reason: 'popup');
    await tester.tap(find.byKey(const ValueKey('upgrade-popup-close')));
    expect(await probe.worst(covers, 40), closeTo(0, 1), reason: 'back');
    expect(popup, findsNothing);
    final sheet = find.byKey(const ValueKey('finding-sheet-card'));
    expect(await probe.slide(sheet, -200), closeTo(0, 1), reason: 'after');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('bug 2026-11-30: the popup is remembered per trip id; a '
      'reopened app (same trip) never shows it again', (tester) async {
    SharedPreferences.setMockInitialValues({
      'upgrade_popup_shown_trip': 'cf-5',
    });
    await staged(tester, 'cf-5');
    expect(find.byKey(const ValueKey('upgrade-popup')), findsNothing);
  });

  testWidgets('bug 2026-11-30: showing the popup stores the trip id', (
    tester,
  ) async {
    await staged(tester, 'cf-6');
    expect(find.byKey(const ValueKey('upgrade-popup')), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('upgrade_popup_shown_trip'), 'cf-6');
  });
}
