import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A ride on the app's stand-in server, paid in the car.
Future<String> bookOnServer() async {
  final api = AppScope.instance.api;
  final quoted = await api.post(
    '/api/v1/quotes',
    body: <String, dynamic>{
      'rideType': 'economy',
      'pickup': <String, dynamic>{'lat': 59.3, 'lng': 18.0},
      'destination': <String, dynamic>{'lat': 59.4, 'lng': 18.1},
    },
  );
  final quote = Map<String, dynamic>.from(quoted['quote'] as Map);
  final created = await api.post(
    '/api/v1/rides',
    body: <String, dynamic>{
      'categoryId': 'economy',
      'paymentMethod': 'cash',
      'pickupAddress': 'A',
      'destinationAddress': 'B',
      'pickupLat': 59.3,
      'pickupLng': 18.0,
      'destinationLat': 59.4,
      'destinationLng': 18.1,
      'quoteId': quote['id'],
      'quoteSignedPayload': quote['signedPayload'],
      'quoteExpiresAt': quote['expiresAt'],
      'quoteTotalMinor': quote['totalMinor'],
      'fare': <String, dynamic>{
        'amountMinor': quote['totalMinor'],
        'currency': quote['currency'],
      },
    },
  );
  return (created['ride'] as Map)['id'] as String;
}

/// Boss decision 2026-12-22: the "Pay in the car" picture card is not among
/// the search cards of a ride paid another way. Decided once, when the
/// search starts; everything else about the cards stays.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });
  tearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);

  Future<FindingDriverController> open(
    WidgetTester tester, {
    required String label,
    required String brand,
    double price = 3,
    Duration searching = Duration.zero,
    String? rideId,
    ApiClient? onApp,
  }) async {
    rideId ??= 'plan-pay-card';
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    final server = InProcessMockClient();
    final api = onApp ?? ApiClient(client: server);
    final realtime = MockRideRealtime(
      assignAfter: const Duration(days: 1),
      api: api,
    );
    addTearDown(realtime.dispose);
    server.rides[rideId] = {
      'id': rideId,
      'status': 'findingDriver',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'categoryId': 'economy',
      'paymentMethodId': brand,
    };
    AppScope.instance.ride
      ..rideId = rideId
      ..status = RideStatus.findingDriver
      ..suppressRestore = false
      ..authoritativeVersion = 1
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = brand;
    final controller = FindingDriverController(realtime: realtime, api: api);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
    unawaited(
      nav.currentState!.push(
        RideStageTransition(
          FindingDrivers(
            pickupAddress: 'Pickup 1',
            destinationAddress: 'Destination 2',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.3143, 18.0735),
            rideType: 'Movera',
            price: price,
            paymentMethod: label,
            paymentMethodId: brand,
            realtime: realtime,
            searchStartedAt: DateTime.now().subtract(searching),
            controller: controller,
          ),
          settings: const RouteSettings(name: AppRoutes.findingDriver),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 2));
    return controller;
  }

  const all = ['safety', 'payment', 'places', 'game'];
  const without = ['safety', 'places', 'game'];
  final cards = find.byType(SearchingCardStack, skipOffstage: false);
  List<String> ids(WidgetTester tester) =>
      tester.widget<SearchingCardStack>(cards).cards.map((c) => c.id).toList();
  SearchingCardStackState stack(WidgetTester tester) =>
      tester.state<SearchingCardStackState>(cards);

  for (final (label, brand) in [
    ('Apple Pay', 'apple'),
    ('Google Pay', 'google_pay'),
    ('Visa •••• 1234', 'card:pm_1'),
  ]) {
    testWidgets('$label ride: no Pay in the car card', (tester) async {
      await open(tester, label: label, brand: brand);
      expect(ids(tester), without);
    });
  }

  for (final (label, brand) in [('Cash', 'cash'), ('Pay in the car', 'cash')]) {
    testWidgets('control: a ride paid in the car ($label) has all four', (
      tester,
    ) async {
      await open(tester, label: label, brand: brand);
      expect(ids(tester), all);
    });
  }

  for (final (label, brand, place) in [
    ('Apple Pay', 'apple', 2),
    ('Cash', 'cash', 3),
  ]) {
    testWidgets('$label: Play on the game card still opens the game', (
      tester,
    ) async {
      await open(tester, label: label, brand: brand);
      stack(tester).stopAuto();
      for (var i = 0; i < place; i++) {
        stack(tester).go(1);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(ids(tester)[stack(tester).index], 'game');
      tester.widget<SearchingCardStack>(cards).onAction('game');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.byKey(const ValueKey('race-surface'), skipOffstage: false),
        findsOneWidget,
      );
    });
  }

  testWidgets('changed to a card during the search: nothing jumps and the card '
      'names the chosen method', (tester) async {
    // No map: its platform view never answers.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) => Completer<Object?>().future,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      ),
    );
    final id = await tester.runAsync(bookOnServer);
    await open(
      tester,
      label: 'Cash',
      brand: 'cash',
      rideId: id,
      onApp: AppScope.instance.api,
    );
    expect(ids(tester), all);
    stack(tester).stopAuto();
    stack(tester).go(1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(stack(tester).index, 1);
    await tester.tap(find.byKey(const ValueKey('search-more-menu')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final row = find.byKey(const ValueKey('ride-details-payment'));
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(row);
    Future<void> settle() async {
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle();
    await tester.tap(
      find.byKey(const ValueKey('payment-row-card:demo-visa-4242')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await settle();
    await settle();
    expect(AppScope.instance.ride.bookedPaymentMethodId, startsWith('card:'));
    expect(ids(tester), all);
    expect(stack(tester).index, 1);
    // Owner 2026-12-22: the card names the chosen method, in its place.
    final card = tester.widget<SearchingCardStack>(cards).cards[1];
    expect(card.titleIn('en'), 'Visa •••• 4242');
    expect(card.textIn('en'), 'You pay in the app. Nothing to pay in the car.');
    // Not the photo of a customer paying the driver.
    final front = find.descendant(
      of: find.ancestor(
        of: find.text('Visa •••• 4242', skipOffstage: false),
        matching: find.byType(Column, skipOffstage: false),
      ),
      matching: find.byType(Image, skipOffstage: false),
      skipOffstage: false,
    );
    final picture = tester.widget<Image>(front.first).image as AssetImage;
    expect(picture.assetName, isNot(contains('card_payment')));
    expect(
      SearchingCardStack.builtInImages.values,
      isNot(contains(picture.assetName)),
    );
    // Ready before the change: no empty box.
    final kept = await picture.obtainCacheStatus(
      configuration: ImageConfiguration.empty,
    );
    expect(kept!.untracked, isFalse);
    expect(
      find.descendant(
        of: cards,
        matching: find.text('Pay in the car', skipOffstage: false),
        skipOffstage: false,
      ),
      findsNothing,
    );
    // Close Ride details, still open from the change.
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.byKey(const ValueKey('ride-details-payment')), findsNothing);
    // Its button opens the ride's details, never "You pay the driver".
    tester.widget<SearchingCardStack>(cards).onAction('payment');
    await settle();
    expect(find.byKey(const ValueKey('ride-details-payment')), findsOneWidget);
    expect(find.text(L10n.current.payInCarInfoTitle), findsNothing);
  });
}
