// Ride details while searching: the row "Faster pickup · Add money" (c4,
// approved 2026-12-18) stands there exactly while a raise is possible, and
// opens the raise box of the search sheet with its steps in sight.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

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

class _Server extends http.BaseClient {
  _Server(this.inner);
  final InProcessMockClient inner;
  final changes = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.method != 'GET') {
      final body = request is http.Request ? request.body : '';
      changes.add('${request.method} ${request.url.path} $body');
    }
    return inner.send(request);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late GoogleMapsFlutterPlatform maps;
  late _Feed feed;
  late _Server server;
  late FindingDriverController match;
  const id = 'add-money';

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
    L10n.use('en');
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

  Future<void> search(
    WidgetTester tester, {
    double price = 200,
    Size size = const Size(390, 844),
    double text = 1,
    String language = 'en',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    L10n.use(language);
    server = _Server(InProcessMockClient());
    server.inner.rides[id] = {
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
    addTearDown(feed.dispose);
    match = FindingDriverController(
      realtime: feed,
      api: ApiClient(client: server),
    );
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: const Scaffold(body: SizedBox()),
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
            price: price,
            paymentMethod: 'Cash',
            paymentMethodId: 'cash',
            realtime: feed,
            searchStartedAt: DateTime.now(),
            controller: match,
          ),
        ),
      ),
    );
    await wait(tester, 20);
  }

  final row = find.byKey(const ValueKey('ride-details-faster-pickup'));
  final confirm = find.byKey(const ValueKey('raise-bid-confirm'));

  Future<void> details(WidgetTester tester) async {
    final menu = find.byKey(const ValueKey('search-more-menu'));
    tester.widget<InkWell>(menu).onTap!();
    await wait(tester, 6);
    expect(find.byType(RideDetailsSheet), findsOneWidget);
  }

  for (final (size, text) in [
    (const Size(390, 844), 1.0),
    (const Size(390, 844), 2.0),
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
  ]) {
    testWidgets('200 kr, searching: the row opens the raise box, its button '
        'in sight; the raise is sent once (${size.width} wide, text $text)', (
      tester,
    ) async {
      await search(tester, size: size, text: text);
      await details(tester);
      expect(row, findsOneWidget);
      await tester.ensureVisible(row);
      await wait(tester, 3);
      await tester.tap(row);
      await wait(tester, 16);
      expect(find.byType(RideDetailsSheet), findsNothing);
      expect(confirm.hitTestable(), findsOneWidget);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(size.height));
      expect(server.changes, isEmpty, reason: 'nothing is sent by the tap');
      final step = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('raise-bid-step-'),
      );
      await tester.tap(step.first);
      await tester.pump();
      await tester.tap(confirm);
      await wait(tester, 10);
      expect(
        server.changes.single,
        allOf(
          startsWith('PATCH /api/v1/rides/$id '),
          contains('"offerIncrease":{"amountMinor":5000,"currency":"SEK"}'),
        ),
      );
    });
  }

  for (final (language, words) in [
    ('en', ('Faster pickup', 'Add money')),
    ('sv', ('Snabbare upphämtning', 'Lägg till pengar')),
    ('fr', ('Prise en charge plus rapide', "Ajouter de l'argent")),
  ]) {
    testWidgets('$language: the words of the row', (tester) async {
      await search(tester, language: language);
      await details(tester);
      for (final word in [words.$1, words.$2]) {
        expect(
          find.descendant(of: row, matching: find.text(word)),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('3 kr: no step fits, no row', (tester) async {
    await search(tester, price: 3);
    await details(tester);
    expect(row, findsNothing);
  });

  testWidgets('a blocked rider: no row; blocked while the sheet is open: it '
      'goes, and comes back', (tester) async {
    await search(tester);
    await details(tester);
    expect(row, findsOneWidget);
    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await tester.pump();
    expect(row, findsNothing);
    RiderModeration.current.value = RiderModeration.none;
    await tester.pump();
    expect(row, findsOneWidget);
  });

  testWidgets('a driver is found while the sheet is open: the row goes, a '
      'late tap raises nothing', (tester) async {
    await search(tester);
    await details(tester);
    final late = tester.widget<RideDetailsSheet>(find.byType(RideDetailsSheet));
    expect(row, findsOneWidget);
    feed.events.add(
      RideRealtimeEvent(
        tripId: id,
        status: RideStatus.driverAssigned,
        sequence: 5,
        payload: {
          'driver': {'id': 'd1', 'firstName': 'Driver'},
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(match.canOpenRaise, isFalse, reason: 'setup: a driver is found');
    expect(row, findsNothing);
    late.onFasterPickup!();
    await wait(tester);
    expect(confirm, findsNothing);
    expect(server.changes, isEmpty);
  });

  testWidgets('after a driver has accepted (active ride): no row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    RideSnapshotStore.rideLive.value = false;
    AppScope.instance.ride.reset();
    RideRestoreCoordinator.instance.debugNewStart();
    await RideSnapshotStore.save(
      RideSnapshot(
        status: RideStatus.driverArriving,
        savedAt: DateTime.now(),
        pickupAddress: 'A',
        destinationAddress: 'B',
        pickupLat: 59.3293,
        pickupLng: 18.0686,
        destinationLat: 59.3326,
        destinationLng: 18.0649,
        rideType: 'Movera',
        price: 200,
        paymentMethod: 'Cash',
        rideId: 'trp_going',
        driver: const MatchedDriver(id: 'd1', firstName: 'Driver'),
        version: 12,
      ),
    );
    await tester.pumpWidget(const MoveraApp());
    await wait(tester);
    tester
        .widget<WaitingRideDetailsCard>(find.byType(WaitingRideDetailsCard))
        .onMore!();
    await wait(tester);
    expect(find.byType(RideDetailsSheet), findsOneWidget);
    expect(row, findsNothing);
    AppScope.instance.rideRealtime.cancelRide();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
