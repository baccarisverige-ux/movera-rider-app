import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/open_cancel_via_menu.dart';
import '../fixtures/fake_maps_platform.dart';

const _banned = RiderModeration(level: ModerationLevel.banned);

class _Feed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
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
  void dispose() => events.close();
}

/// Offers an upgrade (with its popup); the rest is the in-process mock.
class _Server extends http.BaseClient {
  _Server(this.inner);
  final InProcessMockClient inner;
  final paths = <String>[];

  /// The bodies of `POST …/cancel`.
  final cancels = <Map<String, dynamic>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    paths.add(request.url.path);
    if (request is http.Request && request.url.path.endsWith('/cancel')) {
      cancels.add(jsonDecode(request.body) as Map<String, dynamic>);
    }
    if (!request.url.path.endsWith('/upgrade-quote')) {
      return inner.send(request);
    }
    final cancelSheet = (request as http.Request).body.contains('cancel_sheet');
    final body = jsonEncode({
      'kind': 'category',
      'tripId': 'trp',
      'fromCategoryId': 'economy',
      'toCategoryId': 'priority',
      'upgradeQuoteId': 'qte_1',
      'fare': {'amountMinor': 33900, 'currency': 'SEK'},
      'difference': {'amountMinor': 8000, 'currency': 'SEK'},
      'etaMinutes': 4,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(seconds: 30))
          .toIso8601String(),
      'validitySeconds': 30,
      if (!cancelSheet) 'popup': {'seconds': 25, 'sound': false},
    });
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

/// Plan job 19 (contract runningRide): a blocked rider with a ride that is
/// going never sees a button the server refuses. One test per button; each
/// one is there for a rider who is not blocked. Destination, stops and
/// payment: `job19_blocked_during_ride_test.dart`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late GoogleMapsFlutterPlatform maps;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    RiderModeration.current.value = RiderModeration.none;
    maps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
  });
  tearDown(() {
    RiderModeration.current.value = RiderModeration.none;
    AppScope.instance.ride.bookedPaymentMethodId = null;
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  Future<void> wait(WidgetTester tester, [int tenths = 10]) async {
    for (var i = 0; i < tenths; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  late _Feed feed;
  late _Server server;

  Future<void> search(
    WidgetTester tester, {
    Duration ago = Duration.zero,
  }) async {
    phone(tester);
    const id = 'blocked-search';
    final mock = InProcessMockClient();
    mock.rides[id] = {
      'id': id,
      'status': 'findingDriver',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'categoryId': 'economy',
      'paymentMethodId': 'cash',
    };
    AppScope.instance.ride
      ..rideId = id
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = 1
      ..authoritativeUpdatedAt = null
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = 'cash';
    feed = _Feed();
    server = _Server(mock);
    addTearDown(feed.dispose);
    final api = ApiClient(
      client: server,
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: AppRoutes.findingDriver),
          builder: (_) => FindingDrivers(
            pickupAddress: 'Sergels torg',
            destinationAddress: 'Medborgarplatsen',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: 259,
            paymentMethod: 'Pay in car',
            realtime: feed,
            searchStartedAt: DateTime.now().subtract(ago),
            controller: FindingDriverController(realtime: feed, api: api),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> block(WidgetTester tester) async {
    RiderModeration.current.value = _banned;
    await wait(tester);
  }

  testWidgets('raise the price: gone', (tester) async {
    await search(tester, ago: const Duration(seconds: 50));
    expect(find.byType(RaiseBidRow, skipOffstage: false), findsOneWidget);
    await block(tester);
    expect(find.byType(RaiseBidRow, skipOffstage: false), findsNothing);
  });

  final popup = find.byKey(const ValueKey('upgrade-popup'));

  testWidgets('the upgrade popup on the screen: gone, also after the block', (
    tester,
  ) async {
    await search(tester);
    await wait(tester, 20);
    expect(popup, findsOneWidget);
    await block(tester);
    expect(popup, findsNothing);
    RiderModeration.current.value = RiderModeration.none;
    await wait(tester);
    expect(popup, findsNothing);
  });

  testWidgets('the upgrade popup: does not come', (tester) async {
    RiderModeration.current.value = _banned;
    await search(tester);
    await wait(tester, 40);
    expect(popup, findsNothing);
  });

  for (final blocked in [false, true]) {
    testWidgets('the upgrade card on the cancel sheet, blocked: $blocked', (
      tester,
    ) async {
      if (blocked) RiderModeration.current.value = _banned;
      await search(tester);
      await wait(tester, 270);
      await openCancelViaMenu(tester);
      await wait(tester);
      expect(
        find.text('Faster pickup with Priority'),
        blocked ? findsNothing : findsOneWidget,
      );
      // A 6b: the reason goes with the cancel, which the server takes from a
      // blocked rider too, so he is asked as well.
      expect(
        find.byWidgetPredicate(
          (w) => '${w.key}'.contains('cancel-reason-'),
          skipOffstage: false,
        ),
        findsWidgets,
      );
      expect(find.byKey(const ValueKey('cancel-ride-confirm')), findsOneWidget);
    });
  }

  for (final blocked in [false, true]) {
    testWidgets('a reason picked before the block, blocked: $blocked', (
      tester,
    ) async {
      await search(tester);
      await wait(tester, 270);
      await openCancelViaMenu(tester);
      await wait(tester);
      final confirm = find.byKey(const ValueKey('cancel-ride-confirm'));
      final reason = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('cancel-reason-'),
      );
      if (reason.evaluate().isEmpty) {
        await tester.tap(confirm);
        await wait(tester);
      }
      await tester.tap(reason.first);
      await wait(tester, 2);
      if (blocked) await block(tester);
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(server.paths.where((p) => p.endsWith('/cancel')), hasLength(1));
      expect(server.paths.where((p) => p.endsWith('/cancel-reason')), isEmpty);
      // A 6b: the first reason of the sheet, in the cancel itself.
      expect(server.cancels.single['reasonCode'], 'pickup_incorrect');
    });
  }

  testWidgets('no reason picked: the cancel goes as before, alone', (
    tester,
  ) async {
    await search(tester);
    await wait(tester, 270);
    await openCancelViaMenu(tester);
    await wait(tester);
    await tester.tap(find.byKey(const ValueKey('cancel-ride-confirm')));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    final body = server.cancels.single..remove('expectedVersion');
    expect(body, {
      'reasonCode': 'something_else',
      'shownFee': {'amountMinor': 0, 'currency': 'SEK'},
    });
    expect(server.paths.where((p) => p.endsWith('/cancel-reason')), isEmpty);
  });

  testWidgets('Keep waiting: stays and is sent', (tester) async {
    RiderModeration.current.value = _banned;
    await search(tester);
    feed.events.add(
      RideRealtimeEvent(
        tripId: 'blocked-search',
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
    await wait(tester);
    final keep = find.byKey(
      // Decision 96: "Keep waiting" is the plain word Keep searching
      // beside the late heading; it sends the same answer, once.
      const ValueKey('late-search-keep'),
      skipOffstage: false,
    );
    await tester.ensureVisible(keep);
    await wait(tester, 2);
    await tester.tap(keep);
    await wait(tester);
    expect(
      server.paths.where((p) => p.endsWith('/keep-waiting')),
      hasLength(1),
    );
  });

  Marker? adjust(WidgetTester tester) => tester
      .widget<GoogleMap>(find.byType(GoogleMap))
      .markers
      .where((m) => m.markerId.value == 'pickup-adjust')
      .firstOrNull;

  testWidgets('"Adjust" beside the pickup pin: gone, back after the block', (
    tester,
  ) async {
    await search(tester);
    expect(adjust(tester), isNotNull);
    await block(tester);
    expect(adjust(tester), isNull);
    RiderModeration.current.value = RiderModeration.none;
    await wait(tester);
    expect(adjust(tester), isNotNull);
  });

  testWidgets('moving the pickup when the block comes: closed', (tester) async {
    await search(tester);
    adjust(tester)!.onTap!();
    await wait(tester);
    final card = find.byKey(const ValueKey('pickup-edit-card'));
    expect(card, findsOneWidget);
    await block(tester);
    expect(card, findsNothing);
  });

  Future<ReservationController> booked() async {
    final c = ReservationController(
      store: LocalReservationRepository(
        storage: MemoryReservationStorage(),
        nextId: () => 'rsv_1',
      ),
      clock: () => DateTime(2026, 10, 15, 9),
    );
    await c.create(
      ReservationDraft(
        scheduledPickupAt: DateTime(2026, 10, 16, 8),
        pickup: const ReservationPlace(label: 'Stockholm Central'),
        destination: const ReservationPlace(label: 'Arlanda Airport'),
        categoryId: 'economy',
        categoryName: 'Movera',
        categoryImage: 'assets/images/rides/movera.webp',
        price: 459,
        paymentMethod: 'Cash',
      ),
    );
    return c;
  }

  final pages = <String, Widget Function(ReservationController)>{
    'the booked ride': (c) =>
        UpcomingReservationPage(reservationId: 'rsv_1', controller: c),
    'just booked': (c) =>
        RideScheduledPage(reservationId: 'rsv_1', controller: c),
  };
  for (final page in pages.entries) {
    testWidgets('${page.key}, change the time or plan a return: gone', (
      tester,
    ) async {
      phone(tester);
      tester.view.physicalSize = const Size(390, 3000);
      final c = await booked();
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(home: page.value(c)),
        ),
      );
      await tester.pumpAndSettle();
      final edit = find.textContaining('Edit');
      final back = find.textContaining('eturn');
      expect(edit, findsWidgets);
      expect(back, findsWidgets);
      await block(tester);
      expect(edit, findsNothing);
      expect(back, findsNothing);
    });
  }
}
