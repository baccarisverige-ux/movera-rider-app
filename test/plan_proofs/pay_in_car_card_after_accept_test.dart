import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// The same rule after a driver has accepted: on the way, arrived and on
/// trip show no "Pay in the car" card on a ride paid another way. Decided
/// once per sheet, so nothing jumps.
const _driver = MatchedDriver(
  id: 'drv_1',
  firstName: 'Ali',
  rating: 4.92,
  tripCount: 1284,
  vehicleMake: 'Toyota',
  vehicleModel: 'Corolla',
  vehicleColor: 'Vit',
  plate: 'ABC 123',
  yearsOnMovera: 3,
);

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
  void dispose() {}
}

/// A ride on the app's stand-in server, paid in the car.
Future<String> _bookOnServer() async {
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

const _all = ['safety', 'payment', 'places', 'game'];
const _without = ['safety', 'places', 'game'];
final _cards = find.byType(SearchingCardStack, skipOffstage: false);
List<String> _ids(WidgetTester tester) =>
    tester.widget<SearchingCardStack>(_cards).cards.map((c) => c.id).toList();
SearchingCardStackState _stack(WidgetTester tester) =>
    tester.state<SearchingCardStackState>(_cards);

Widget _app(Widget home, {String lang = 'en'}) => MoveraScreenUtilInit(
  builder: (_, _) => MaterialApp(
    locale: Locale(lang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

Future<void> _open(
  WidgetTester tester, {
  required String label,
  required String brand,
  required RideStatus status,
  String id = 'trp_1',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  AppScope.instance.ride.restoreFromBackend(status, id: id);
  AppScope.instance.ride.bookedPaymentMethodId = brand;
  addTearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);
  await tester.pumpWidget(
    _app(
      WaitingForDriver(
        pickupAddress: 'Pickup 1',
        destinationAddress: 'Destination 2',
        pickupPosition: const LatLng(59.33, 18.07),
        destinationPosition: const LatLng(59.34, 18.06),
        rideType: 'Movera',
        price: 259,
        paymentMethod: label,
        driver: _driver,
        realtime: _Feed(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle(const Duration(milliseconds: 250));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MessagesRepository.clearAllSessions();
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
  });

  for (final status in [
    RideStatus.driverAssigned,
    RideStatus.driverWaiting,
    RideStatus.tripInProgress,
  ]) {
    for (final (label, brand, cards) in [
      ('Apple Pay', 'apple', _without),
      ('Visa •••• 1234', 'card:pm_1', _without),
      ('Cash', 'cash', _all),
    ]) {
      testWidgets('${status.name}, $label: ${cards.length} cards', (
        tester,
      ) async {
        await _open(tester, label: label, brand: brand, status: status);
        expect(_ids(tester), cards);
      });
    }
  }

  testWidgets('Apple Pay: Play on the game card still opens the game', (
    tester,
  ) async {
    await _open(
      tester,
      label: 'Apple Pay',
      brand: 'apple',
      status: RideStatus.driverAssigned,
    );
    _stack(tester).stopAuto();
    for (var i = 0; i < 2; i++) {
      _stack(tester).go(1);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    expect(_ids(tester)[_stack(tester).index], 'game');
    tester.widget<SearchingCardStack>(_cards).onAction('game');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.byKey(const ValueKey('race-surface'), skipOffstage: false),
      findsOneWidget,
    );
  });

  for (final status in [RideStatus.driverAssigned, RideStatus.tripInProgress]) {
    testWidgets('${status.name}: changed to a card, nothing jumps and the '
        'card names it', (tester) async {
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
      Future<void> settle() async {
        for (var i = 0; i < 15; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      final id = await tester.runAsync(_bookOnServer);
      await _open(
        tester,
        label: 'Cash',
        brand: 'cash',
        status: status,
        id: id!,
      );
      _stack(tester).stopAuto();
      _stack(tester).go(1);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      SearchingCardSettings card() =>
          tester.widget<SearchingCardStack>(_cards).cards[1];
      expect(card().titleIn('en'), 'Pay in the car');
      Future<void> details() async {
        final more = find.byKey(const ValueKey('waiting-more'));
        await tester.ensureVisible(more);
        await tester.pump();
        await tester.tap(more);
        await settle();
      }

      await details();
      final row = find.byKey(const ValueKey('ride-details-payment'));
      await tester.ensureVisible(row);
      await tester.pump();
      await tester.tap(row);
      await settle();
      await tester.tap(
        find.byKey(const ValueKey('payment-row-card:demo-visa-4242')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await settle();
      await settle();
      expect(AppScope.instance.ride.bookedPaymentMethodId, startsWith('card:'));
      expect(_ids(tester), _all);
      expect(_stack(tester).index, 1);
      expect(card().titleIn('en'), 'Visa •••• 4242');
      expect(
        card().textIn('en'),
        'You pay in the app. Nothing to pay in the car.',
      );
      // Ride details may still be open from before the change.
      if (row.evaluate().isNotEmpty) {
        await tester.binding.handlePopRoute();
        await settle();
      }
      expect(row, findsNothing);
      tester.widget<SearchingCardStack>(_cards).onAction('payment');
      await settle();
      expect(row, findsOneWidget);
      expect(find.text(L10n.current.payInCarInfoTitle), findsNothing);
    });
  }

  for (final (lang, text) in [
    ('en', 'You pay in the app. Nothing to pay in the car.'),
    ('sv', 'Du betalar i appen. Inget att betala i bilen.'),
    ('fr', "Vous payez dans l'application. Rien à payer dans la voiture."),
  ]) {
    testWidgets('$lang: the words, and back to the car card again', (
      tester,
    ) async {
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      Widget panel(String method) => _app(
        Scaffold(
          body: RiderInTripPanel(
            destinationAddress: 'Destination 2',
            rideType: 'Movera',
            paymentMethod: method,
            price: 150,
            driver: null,
            rideId: 'trp_1',
            onOpenProfile: () {},
            onCall: () {},
            onCancel: () {},
          ),
        ),
        lang: lang,
      );
      SearchingCardSettings card() =>
          tester.widget<SearchingCardStack>(_cards).cards[1];
      await tester.pumpWidget(panel('cash'));
      await tester.pump();
      final before = card();
      await tester.pumpWidget(panel('Apple Pay'));
      await tester.pump();
      expect(_ids(tester), _all);
      expect(card().titleIn(lang), 'Apple Pay');
      expect(card().textIn(lang), text);
      expect(card().image, isNot(before.image));
      await tester.pumpWidget(panel('cash'));
      await tester.pump();
      expect(card().titleIn(lang), before.titleIn(lang));
      // The old photo again.
      expect(card().image, before.image);
    });
  }
}
