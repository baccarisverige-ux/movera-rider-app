import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Lane B job 1 (Rules plan/LANE-B-JOB1-STEPS-S2.md R-5, contract 0.18.209
/// `TripProjection.moveraCredit`, fixed when the trip starts): on board, the
/// trip screen says what the rider pays the driver in the car: the server's
/// `TripProjection.cashToCollect` when the projection carries it (owner D4,
/// wallet first), else the contract's cashDue (fare − wallet part − Movera's
/// credit). No credit (switch OFF, card) = today's screen: no new line.
const _line = ValueKey<String>('trip-pay-in-car');

void _noop() {}

Future<void> _pump(
  WidgetTester tester, {
  String paymentMethod = 'cash',
  int walletMinor = 0,
  Money? moveraCredit,
  Money? payInCar,
  double price = 150,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RiderInTripPanel(
          destinationAddress: 'Genetaleden 9, Malmö',
          rideType: 'Movera',
          paymentMethod: paymentMethod,
          walletAmountMinor: walletMinor,
          price: price,
          currency: 'SEK',
          moveraCredit: moveraCredit,
          payInCar: payInCar,
          driver: null,
          rideId: 'trp_credit',
          status: RideStatus.tripInProgress,
          onOpenProfile: _noop,
          onCall: _noop,
          onCancel: _noop,
        ),
      ),
    ),
  );
  await tester.pump();
}

String? _text(WidgetTester tester) {
  final found = find.byKey(_line);
  if (found.evaluate().isEmpty) return null;
  return tester.widget<Text>(found).data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));

  testWidgets('150 kr, Movera pays 15: "Pay the driver 135,00 kr in the car"', (
    tester,
  ) async {
    await _pump(tester, moveraCredit: const Money(1500, 'SEK'));
    expect(_text(tester), 'Pay the driver 135,00 kr in the car');
  });

  testWidgets('with a 25 kr wallet part: 110,00 kr', (tester) async {
    await _pump(
      tester,
      walletMinor: 2500,
      moveraCredit: const Money(1500, 'SEK'),
    );
    expect(_text(tester), 'Pay the driver 110,00 kr in the car');
  });

  testWidgets('sv and fr', (tester) async {
    L10n.use('sv');
    await _pump(tester, moveraCredit: const Money(1500, 'SEK'));
    expect(_text(tester), 'Betala föraren 135,00 kr i bilen');
    L10n.use('fr');
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, moveraCredit: const Money(1500, 'SEK'));
    expect(_text(tester), 'Payez 135,00 kr au chauffeur');
  });

  testWidgets('no credit (switch OFF): no new line, today\'s screen', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(_line), findsNothing);
    await _pump(tester, moveraCredit: const Money(0, 'SEK'));
    expect(find.byKey(_line), findsNothing);
  });

  testWidgets('a card trip never shows it', (tester) async {
    await _pump(
      tester,
      paymentMethod: 'card',
      moveraCredit: const Money(1500, 'SEK'),
    );
    expect(find.byKey(_line), findsNothing);
  });

  testWidgets('a credit in another currency is not this trip\'s', (
    tester,
  ) async {
    await _pump(tester, moveraCredit: const Money(1500, 'EUR'));
    expect(find.byKey(_line), findsNothing);
  });

  testWidgets('owner D4, wallet first: total 100, wallet 90, Movera 10: the '
      'server says pay in the car 0', (tester) async {
    await _pump(
      tester,
      price: 100,
      walletMinor: 9000,
      moveraCredit: const Money(1000, 'SEK'),
      payInCar: const Money(0, 'SEK'),
    );
    expect(_text(tester), 'Pay the driver 0,00 kr in the car');
  });

  testWidgets('the server\'s cashToCollect is shown as it is, never worked '
      'out again on the phone', (tester) async {
    // The stored credit is 20 but only 10 fits after the 90 kr wallet part
    // (contract moveraCredit.order): the server says 0, the phone shows 0.
    await _pump(
      tester,
      price: 100,
      walletMinor: 9000,
      moveraCredit: const Money(2000, 'SEK'),
      payInCar: const Money(0, 'SEK'),
    );
    expect(_text(tester), 'Pay the driver 0,00 kr in the car');
    // A server amount that differs from fare − wallet − credit wins.
    await _pump(
      tester,
      moveraCredit: const Money(1500, 'SEK'),
      payInCar: const Money(14000, 'SEK'),
    );
    expect(_text(tester), 'Pay the driver 140,00 kr in the car');
  });

  testWidgets('a cashToCollect with no Movera credit adds nothing (today)', (
    tester,
  ) async {
    await _pump(tester, payInCar: const Money(15000, 'SEK'));
    expect(find.byKey(_line), findsNothing);
  });

  test('the realtime event carries TripProjection.moveraCredit', () {
    final event = RideRealtimeEvent(
      tripId: 'trp_credit',
      status: RideStatus.tripInProgress,
      sequence: 3,
      payload: {
        moveraCreditKey: {'amountMinor': 1500, 'currency': 'SEK'},
      },
    );
    expect(event.moveraCredit, const Money(1500, 'SEK'));
    expect(event.tripCashToCollect, isNull);
    expect(
      RideRealtimeEvent(
        tripId: 'trp_credit',
        status: RideStatus.tripInProgress,
        sequence: 4,
        payload: {
          tripCashToCollectKey: {'amountMinor': 0, 'currency': 'SEK'},
        },
      ).tripCashToCollect,
      const Money(0, 'SEK'),
    );
    expect(
      RideRealtimeEvent(
        tripId: 'trp_credit',
        status: RideStatus.tripInProgress,
        sequence: 3,
      ).moveraCredit,
      isNull,
    );
  });
}
