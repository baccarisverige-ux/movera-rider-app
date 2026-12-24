import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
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

/// Plan job 2 (B11): "Finding your driver" names the ride's real payment
/// method.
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
    rideId ??= 'plan-job-2';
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

  String payLine(WidgetTester tester) => tester
      .widget<SearchAddressCard>(
        find.byType(SearchAddressCard, skipOffstage: false),
      )
      .payLine;

  testWidgets('control: a cash ride says Pay in the car', (tester) async {
    await open(tester, label: 'Pay in car', brand: 'cash');
    expect(payLine(tester), contains('Pay in the car'));
  });

  testWidgets('an Apple Pay ride says Apple Pay', (tester) async {
    await open(tester, label: 'Apple Pay', brand: 'apple');
    expect(payLine(tester), contains('Apple Pay'));
    expect(payLine(tester), isNot(contains('Pay in the car')));
  });

  testWidgets('a saved-card ride says the card', (tester) async {
    await open(tester, label: 'Visa •••• 4242', brand: 'card:pm_visa4242');
    expect(payLine(tester), contains('4242'));
    expect(payLine(tester), isNot(contains('Pay in the car')));
  });

  testWidgets('a Google Pay ride says Google Pay', (tester) async {
    await open(tester, label: 'Google Pay', brand: 'google_pay');
    expect(payLine(tester), 'Payment: Google Pay');
  });

  // The picture card "Pay in the car" under the address card is left as it
  // is: the owner decides about it (job 2, question 2).
  testWidgets('no "Pay in the car" outside the picture cards on an Apple Pay '
      'search', (tester) async {
    await open(tester, label: 'Apple Pay', brand: 'apple');
    final inCards = find.descendant(
      of: find.byType(SearchingCardStack, skipOffstage: false),
      matching: find.byType(Text, skipOffstage: false),
      skipOffstage: false,
    );
    final cards = tester.widgetList<Text>(inCards).toSet();
    final texts = tester
        .widgetList<Text>(
          find.textContaining('Pay in the car', skipOffstage: false),
        )
        .where((t) => !cards.contains(t))
        .map((t) => t.data)
        .toList();
    expect(texts, isEmpty);
  });

  for (final (lang, word, cash) in [
    ('sv', 'Betalning: ', 'Betala i bilen'),
    ('fr', 'Paiement\u00a0: ', 'Payer à bord'),
  ]) {
    testWidgets('$lang: the real method, and the same words for cash', (
      tester,
    ) async {
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      await open(tester, label: 'Apple Pay', brand: 'apple');
      expect(payLine(tester), '${word}Apple Pay');
      await tester.pumpWidget(const SizedBox());
      await open(tester, label: 'Cash', brand: 'cash');
      expect(payLine(tester), '$word$cash');
    });
  }

  testWidgets('a change to a card during the search changes the line', (
    tester,
  ) async {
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
    expect(payLine(tester), contains('Pay in the car'));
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
    expect(payLine(tester), 'Payment: Visa •••• 4242');
  });

  testWidgets('the "+ Stop" button, design A: light grey, no line, 26 high', (
    tester,
  ) async {
    await open(tester, label: 'Apple Pay', brand: 'apple');
    final chip = find.byKey(
      const ValueKey('search-add-stop-chip'),
      skipOffstage: false,
    );
    expect(tester.getSize(chip).height, 26);
    ShapeDecoration? look;
    for (final e
        in find
            .descendant(
              of: chip,
              matching: find.byType(DecoratedBox, skipOffstage: false),
              skipOffstage: false,
            )
            .evaluate()) {
      final d = (e.widget as DecoratedBox).decoration;
      if (d is ShapeDecoration) look = d;
    }
    // Rider look, clean (owner 2026-12-24): light grey.
    expect(look!.color, RiderLook.softButton);
    expect(look.shape, const StadiumBorder());
    expect(
      find.descendant(
        of: chip,
        matching: find.text('Stop', skipOffstage: false),
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    // The plus is drawn, not a letter: one upright and one flat line.
    final plus = find.descendant(
      of: chip,
      matching: find.byType(CustomPaint, skipOffstage: false),
      skipOffstage: false,
    );
    expect(tester.getSize(plus), const Size.square(9));
    const ink = RiderLook.blueTextOnGrey;
    expect(
      tester.renderObject(plus),
      paints
        ..line(
          p1: const Offset(4.5, 0.9),
          p2: const Offset(4.5, 8.1),
          color: ink,
        )
        ..line(
          p1: const Offset(0.9, 4.5),
          p2: const Offset(8.1, 4.5),
          color: ink,
        ),
    );
  });
}
