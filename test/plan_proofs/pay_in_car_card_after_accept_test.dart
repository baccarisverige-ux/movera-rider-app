import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

const _all = ['safety', 'payment', 'places', 'game'];
const _without = ['safety', 'places', 'game'];
final _cards = find.byType(SearchingCardStack, skipOffstage: false);
List<String> _ids(WidgetTester tester) =>
    tester.widget<SearchingCardStack>(_cards).cards.map((c) => c.id).toList();
SearchingCardStackState _stack(WidgetTester tester) =>
    tester.state<SearchingCardStackState>(_cards);

Widget _app(Widget home) => MoveraScreenUtilInit(
  builder: (_, _) => MaterialApp(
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
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  AppScope.instance.ride.restoreFromBackend(status, id: 'trp_1');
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

  testWidgets('the method changes while the sheet is open: the cards stay', (
    tester,
  ) async {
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
    );
    await tester.pumpWidget(panel('cash'));
    await tester.pump();
    _stack(tester).stopAuto();
    _stack(tester).go(1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(panel('Visa •••• 1234'));
    await tester.pump();
    expect(_ids(tester), _all);
    expect(_stack(tester).index, 1);
  });
}
