// Plan job 3, a promotion on a card ride: every screen adds up to what the
// card is really charged. The answers are the server's own (S1).
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/ride_booking/data/driver_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../active_ride/long_ride_harness.dart' as ride;
import '../trip_details/trip_details_test.dart' as page;
import 's1_card_answers.dart';

typedef Json = Map<String, dynamic>;

Json receiptOf(Json answer, {String? id}) => {
  ...answer['receipt'] as Json,
  'tripId': ?id,
};

/// Every text on the screen, normal spaces.
List<String> texts(WidgetTester t, [Finder? under]) => t
    .widgetList<Text>(
      under == null
          ? find.byType(Text)
          : find.descendant(of: under, matching: find.byType(Text)),
    )
    .map((x) => (x.data ?? '').replaceAll('\u00A0', ' '))
    .toList();

String row(WidgetTester t, String key) =>
    texts(t, find.byKey(ValueKey(key))).join('|');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LastCompletedRide.clear();
    AppScope.instance.ride
      ..restoreFromBackend(RideStatus.idle)
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
    L10n.use('en');
  });

  Future<void> details(WidgetTester t, Json answer) => page.pumpPage(
    t,
    page.testRide(),
    page.completedSource()..receipt = receiptOf(answer, id: 'trip_arlanda'),
  );

  Future<void> openReceipt(WidgetTester t, Json answer) async {
    await details(t, answer);
    final open = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(open);
    await t.tap(open);
    await t.pumpAndSettle();
    expect(find.byType(TripReceiptScreen), findsOneWidget);
  }

  group('the receipt', () {
    for (final (name, answer, credit, pays) in [
      ('card', cardAnswer, 1970, 19730),
      ('card + credit + tip', cardWalletTipAnswer, 1970, 19730),
      ('card, mostly credit', cardMostlyWalletAnswer, 700, 21000),
    ]) {
      test('$name: what the card was charged', () {
        final receipt = ServerReceipt.tryParse(receiptOf(answer))!;
        expect(receipt.moveraCredit, Money(credit, 'SEK'));
        expect(receipt.riderTotal, Money(pays, 'SEK'));
        expect(receipt.cardPaid, Money(answer['taken'] as int, 'SEK'));
      });
    }

    test('a line larger than what the wallet left never goes below 0', () {
      final json = receiptOf(cardMostlyWalletAnswer);
      json['fareLines'] = (cardAnswer['receipt'] as Json)['fareLines'];
      final receipt = ServerReceipt.tryParse(json)!;
      expect(receipt.moveraCredit, const Money(700, 'SEK'));
      expect(receipt.cardPaid, const Money(0, 'SEK'));
    });

    test('no promotion: as before', () {
      final json = receiptOf(cardAnswer);
      json['fareLines'] = (json['fareLines'] as List)
          .where((l) => (l as Map)['code'] != 'discount')
          .toList();
      final receipt = ServerReceipt.tryParse(json)!;
      expect(receipt.moveraCredit, isNull);
      expect(receipt.riderTotal, const Money(21700, 'SEK'));
    });
  });

  group('Trip Details and View receipt', () {
    testWidgets('card: 217,00 - 19,70 = 197,30', (t) async {
      await details(t, cardAnswer);
      expect(row(t, 'trip-ride'), 'Ride|217,00 kr');
      expect(row(t, 'trip-promotion'), 'Movera promotion|−19,70 kr');
      expect(row(t, 'trip-total'), 'Total|197,30 kr');
      expect(find.byKey(const ValueKey('trip-card-paid')), findsNothing);
      await openReceipt(t, cardAnswer);
      expect(texts(t), containsAll(['217,00 kr', '−19,70 kr']));
      expect(texts(t).where((x) => x == '197,30 kr'), hasLength(2));
    });

    testWidgets('card + credit + tip: the wallet and the card add up to the '
        'total', (t) async {
      for (final open in [details, openReceipt]) {
        await open(t, cardWalletTipAnswer);
        expect(texts(t), containsAll(['217,00 kr', '−19,70 kr', '197,30 kr']));
        expect(row(t, 'trip-wallet-paid'), 'Movera Wallet|30,00 kr');
        expect(row(t, 'trip-card-paid'), 'Card|167,30 kr');
      }
    });

    testWidgets('a longer ride too: ride + longer - promotion = total', (
      t,
    ) async {
      final json = receiptOf(cardAnswer, id: 'trip_arlanda');
      json['fareLines'] = [
        ...json['fareLines'] as List,
        {
          'code': 'delay',
          'amount': {'amountMinor': 2000, 'currency': 'SEK'},
        },
      ];
      await page.pumpPage(
        t,
        page.testRide(),
        page.completedSource()..receipt = json,
      );
      expect(row(t, 'trip-ride'), 'Ride|197,00 kr');
      expect(row(t, 'receipt-longer-ride'), 'Longer ride|20,00 kr');
      expect(row(t, 'trip-total'), 'Total|197,30 kr');
    });
  });

  group('Ride completed and the Activity sheet', () {
    Future<void> summary(WidgetTester t, Json answer) async {
      t.view
        ..physicalSize = const Size(390, 1400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RideCompletedTripDetail(
                  controller: RideCompleteController(),
                  rideId: 'trp_s1',
                  receiptLoader: (_) async =>
                      ServerReceipt.tryParse(receiptOf(answer)),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('the summary: Total payment is what she pays', (t) async {
      await summary(t, cardAnswer);
      final all = texts(t);
      expect(all[all.indexOf('Total payment') + 1], '197,30 kr');
      expect(row(t, 'receipt-fare-incl-vat'), 'Fare incl. VAT|217,00 kr');
      expect(row(t, 'receipt-movera-promotion'), 'Movera promotion|−19,70 kr');
      expect(row(t, 'receipt-paid-by-card'), 'Card|197,30 kr');
      expect(
        find.byKey(const ValueKey('receipt-paid-to-driver')),
        findsNothing,
      );
    });

    testWidgets('the big amount on Ride completed is the same', (t) async {
      t.view
        ..physicalSize = const Size(390, 2400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            home: RideCompleted(
              rideId: 'trp_s1',
              receiptLoader: (_) async =>
                  ServerReceipt.tryParse(receiptOf(cardAnswer)),
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      final all = texts(t);
      // The hero and the trip details: twice the label, twice the amount.
      expect(all.where((x) => x == 'Total payment'), hasLength(2));
      expect(all.where((x) => x == '197,30 kr').length, 3);
      expect(all.where((x) => x == '217,00 kr'), hasLength(1));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });

    testWidgets('credit + promotion + tip', (t) async {
      await summary(t, cardWalletTipAnswer);
      final all = texts(t);
      expect(all[all.indexOf('Total payment') + 1], '197,30 kr');
      expect(row(t, 'receipt-wallet-paid'), 'Movera Wallet|−30,00 kr');
      expect(row(t, 'receipt-paid-by-card'), 'Card|167,30 kr');
      expect(row(t, 'receipt-tip'), endsWith('|10,00 kr'));
    });

    testWidgets('the Activity sheet has the same total', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServerReceiptLines(
              rideId: 'trp_s1',
              showTotal: true,
              loader: (_) async =>
                  ServerReceipt.tryParse(receiptOf(cardAnswer)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(row(t, 'receipt-total'), 'Total|197,30 kr');
    });
  });

  /// Not a card, by its method: the shown name is no help ("Movera-plånbok",
  /// "Portefeuille Movera" and "Swish" are not "Cash" or "Wallet").
  const notCards = [
    ('sv', 'Movera-plånbok', 'wallet'),
    ('fr', 'Portefeuille Movera', 'wallet'),
    ('sv', 'Swish', 'swish'),
    ('en', 'Klarna', 'klarna'),
    ('en', 'PayPal', 'paypal'),
    ('sv', 'Företagskonto', 'business'),
    ('sv', 'Betala i bilen', 'cash'),
  ];

  /// The trip as the server sends it for [id]: Klarna comes as "card".
  Json tripBy(String label, String id) => {
    ...cardAnswer['trip'] as Json,
    'paymentMethodLabel': label,
    'paymentMethod': id == 'klarna' ? 'card' : id,
    if (id == 'klarna') 'appPaymentMethod': id,
  };

  group('the Activity list', () {
    String price(Json trip) {
      final record = OnDemandRideHistoryStore.recordFor(
        RideProjection.toSnapshot(trip)!,
        terminalStatus: RideStatus.tripCompleted,
      )!;
      // Kept on the phone and read again: the same.
      return ReservationFormat.price(
        Reservation.tryParse(record.toJson())!,
      ).replaceAll('\u00A0', ' ');
    }

    test('a card ride: what the card pays', () {
      expect(price(cardAnswer['trip'] as Json), '197,30 kr');
      for (final id in ['apple_pay', 'google_pay']) {
        expect(price(tripBy('Kort', id)), '197,30 kr', reason: id);
      }
    });
    for (final (language, label, id) in notCards) {
      test('$label is not a card: as before', () {
        L10n.use(language);
        expect(price(tripBy(label, id)), '217,00 kr');
      });
    }
  });

  test('a ride booked ahead, finished: by its method too', () {
    String price(Json trip) => ReservationFormat.price(
      ApiReservationRepository.reservationOfTrip({
        ...trip,
        'scheduledPickupAt': '2026-12-22T09:00:00.000Z',
      }),
    ).replaceAll('\u00A0', ' ');
    expect(price(cardAnswer['trip'] as Json), '197,30 kr');
    for (final (_, label, id) in notCards) {
      expect(price(tripBy(label, id)), '217,00 kr', reason: label);
    }
  });

  test('an early end: "You pay" is what the card pays', () {
    expect(
      TripDiscount.chargedOf(cardAnswer['trip'] as Json),
      const Money(19730, 'SEK'),
    );
    for (final (_, label, id) in notCards) {
      expect(
        TripDiscount.chargedOf(tripBy(label, id)),
        const Money(21700, 'SEK'),
        reason: label,
      );
    }
  });

  test('a Klarna receipt ("card" + appPaymentMethod): as before', () {
    final receipt = ServerReceipt.tryParse({
      ...receiptOf(cardAnswer),
      'appPaymentMethod': 'klarna',
    })!;
    expect(receipt.moveraCredit, isNull);
    expect(receipt.riderTotal, const Money(21700, 'SEK'));
  });

  group('on board', () {
    String line(WidgetTester t) => t
        .widget<Text>(find.byKey(const ValueKey('trip-summary-line')))
        .data!
        .replaceAll('\u00A0', ' ');

    testWidgets('by card the promotion stays off; dropped at boarding = the '
        'full fare', (t) async {
      final server = ride.TripServer()..ask = null;
      final feed = ride.TripFeed();
      await ride.pumpRide(t, server, feed);
      final trip = cardAnswer['onBoard'] as Json;
      feed.send(more: {fareKey: trip['fare'], fareLinesKey: trip['fareLines']});
      await ride.settle(t);
      expect(line(t), 'Movera · Apple Pay · 197,30 kr');
      feed.send(
        more: {
          fareKey: trip['fare'],
          fareLinesKey: [
            for (final l in trip['fareLines'] as List)
              if ((l as Map)['code'] != 'discount') l,
          ],
        },
      );
      await ride.settle(t);
      expect(line(t), 'Movera · Apple Pay · 217,00 kr');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

    for (final (language, label, id) in notCards) {
      testWidgets('$label is not a card: the fare, as before', (t) async {
        final server = ride.TripServer()..ask = null;
        final feed = ride.TripFeed();
        await ride.pumpRide(
          t,
          server,
          feed,
          language: language,
          paymentLabel: label,
          paymentId: id,
        );
        final trip = cardAnswer['onBoard'] as Json;
        feed.send(
          more: {fareKey: trip['fare'], fareLinesKey: trip['fareLines']},
        );
        await ride.settle(t);
        expect(line(t), contains('217,00 kr'));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 10));
      });
    }

    for (final (name, answer, wallet, said) in [
      (
        'credit',
        cardWalletTipAnswer,
        3000,
        'Movera · Apple Pay 167,30 kr · Wallet 30,00 kr',
      ),
      (
        'mostly credit: no more off than the wallet leaves',
        cardMostlyWalletAnswer,
        21000,
        'Movera · Paid by wallet · 210,00 kr',
      ),
    ]) {
      testWidgets('promotion + $name', (t) async {
        final server = ride.TripServer()..ask = null;
        final feed = ride.TripFeed();
        await ride.pumpRide(t, server, feed, wallet: wallet);
        final trip = answer['onBoard'] as Json;
        feed.send(
          more: {fareKey: trip['fare'], fareLinesKey: trip['fareLines']},
        );
        await ride.settle(t);
        expect(line(t), said);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 10));
      });
    }
  });

  for (final (method, id, pays) in [
    ('Apple Pay', 'apple', 19730),
    ('Kort', 'card:pm_1', 19730),
    for (final (_, label, id) in notCards) (label, id, 21700),
  ]) {
    test('Ride completed before the receipt is read, $method', () async {
      final trip = cardAnswer['trip'] as Json;
      await RideSnapshotStore.save(
        RideProjection.toSnapshot(trip)!.copyWith(
          status: RideStatus.tripInProgress,
          paymentMethod: method,
          paymentMethodId: id,
        ),
      );
      AppScope.instance.ride.restoreFromBackend(
        RideStatus.tripInProgress,
        id: trip['tripId'] as String,
      );
      await ActiveRideController().markCompleted(
        RideStatus.tripCompleted,
        charged: Money.fromWire(trip['fare']),
      );
      expect(LastCompletedRide.charged, Money(pays, 'SEK'));
      expect(
        const TripReceiptRepository().last()!.total,
        formatMoney(Money(pays, 'SEK')),
      );
    });
  }
}
