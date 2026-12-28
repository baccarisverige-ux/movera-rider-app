// Plan job 3, a promotion on a card ride: every screen adds up to what the
// card is really charged. The answers are the server's own (S1).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_live_ride.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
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

/// The answers of S1 plus the field that says what the card paid (contract
/// 0.18.247 `cardPart`, on the trip and on the receipt): S1 did not send it
/// yet, its value is what S1 charged ([taken]).
Json withPart(Json answer, [int? part]) => {
  ...answer,
  for (final view in ['onBoard', 'trip', 'receipt'])
    view: {
      ...answer[view] as Json,
      'cardPart': {'amountMinor': part ?? answer['taken'], 'currency': 'SEK'},
    },
};

final paidCard = withPart(cardAnswer);
final paidWalletTip = withPart(cardWalletTipAnswer);
final paidMostlyWallet = withPart(cardMostlyWalletAnswer);

/// The server's numbers do not add up, or it does not send the field: the
/// screens are as on main, the full price and no promotion line.
final notAgreed = {
  'no cardPart (an older server)': cardAnswer,
  'one minor unit off': withPart(cardAnswer, 19731),
  'the full price was charged': withPart(cardAnswer, 21700),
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
      ('card', paidCard, 1970, 19730),
      ('card + credit + tip', paidWalletTip, 1970, 19730),
      ('card, mostly credit', paidMostlyWallet, 700, 21000),
    ]) {
      test('$name: what the card was charged', () {
        final receipt = ServerReceipt.tryParse(receiptOf(answer))!;
        expect(receipt.moveraCredit, Money(credit, 'SEK'));
        expect(receipt.riderTotal, Money(pays, 'SEK'));
        expect(receipt.cardPart, Money(answer['taken'] as int, 'SEK'));
      });
    }

    test('a line larger than what the wallet left never goes below 0', () {
      final json = receiptOf(paidMostlyWallet);
      json['fareLines'] = (paidCard['receipt'] as Json)['fareLines'];
      final receipt = ServerReceipt.tryParse(json)!;
      expect(receipt.moveraCredit, const Money(700, 'SEK'));
      expect(receipt.cardPart, const Money(0, 'SEK'));
    });

    for (final MapEntry(key: name, value: answer) in notAgreed.entries) {
      test('$name: as before', () {
        final receipt = ServerReceipt.tryParse(receiptOf(answer))!;
        expect(receipt.moveraCredit, isNull);
        expect(receipt.riderTotal, const Money(21700, 'SEK'));
      });
    }

    test('another currency, a broken amount or below 0: as before', () {
      final json = receiptOf(paidCard);
      for (final broken in <Json>[
        {
          'cardPart': {'amountMinor': 19730, 'currency': 'EUR'},
        },
        {'cardPart': 19730},
        {
          'cardPart': {'amountMinor': -100, 'currency': 'SEK'},
        },
        {
          'walletPaid': {'amountMinor': 0, 'currency': 'EUR'},
        },
      ]) {
        final receipt = ServerReceipt.tryParse({...json, ...broken})!;
        expect(receipt.moveraCredit, isNull, reason: '$broken');
        expect(receipt.riderTotal, const Money(21700, 'SEK'));
      }
    });

    test('no promotion: as before', () {
      final json = receiptOf(paidCard);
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
      await details(t, paidCard);
      expect(row(t, 'trip-ride'), 'Ride|217,00 kr');
      expect(row(t, 'trip-promotion'), 'Movera promotion|−19,70 kr');
      expect(row(t, 'trip-total'), 'Total|197,30 kr');
      expect(find.byKey(const ValueKey('trip-card-paid')), findsNothing);
      await openReceipt(t, paidCard);
      expect(texts(t), containsAll(['217,00 kr', '−19,70 kr']));
      expect(texts(t).where((x) => x == '197,30 kr'), hasLength(2));
    });

    testWidgets('the numbers do not agree: one total, no promotion', (t) async {
      for (final answer in notAgreed.values) {
        for (final open in [details, openReceipt]) {
          await open(t, answer);
          expect(texts(t), contains('217,00 kr'));
          expect(texts(t), isNot(contains('197,30 kr')));
          expect(texts(t), isNot(contains('Movera promotion')));
        }
      }
    });

    testWidgets('card + credit + tip: the wallet and the card add up to the '
        'total', (t) async {
      for (final open in [details, openReceipt]) {
        await open(t, paidWalletTip);
        expect(texts(t), containsAll(['217,00 kr', '−19,70 kr', '197,30 kr']));
        expect(row(t, 'trip-wallet-paid'), 'Movera Wallet|30,00 kr');
        expect(row(t, 'trip-card-paid'), 'Card|167,30 kr');
      }
    });

    testWidgets('a longer ride too: ride + longer - promotion = total', (
      t,
    ) async {
      final json = receiptOf(paidCard, id: 'trip_arlanda');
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
      await summary(t, paidCard);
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
                  ServerReceipt.tryParse(receiptOf(paidCard)),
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
      await summary(t, paidWalletTip);
      final all = texts(t);
      expect(all[all.indexOf('Total payment') + 1], '197,30 kr');
      expect(row(t, 'receipt-wallet-paid'), 'Movera Wallet|−30,00 kr');
      expect(row(t, 'receipt-paid-by-card'), 'Card|167,30 kr');
      expect(row(t, 'receipt-tip'), endsWith('|10,00 kr'));
    });

    testWidgets('the numbers do not agree: the summary as before', (t) async {
      for (final answer in notAgreed.values) {
        await summary(t, answer);
        final all = texts(t);
        expect(all[all.indexOf('Total payment') + 1], '217,00 kr');
        expect(
          find.byKey(const ValueKey('receipt-paid-by-card')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('receipt-movera-promotion')),
          findsNothing,
        );
      }
    });

    testWidgets('the Activity sheet has the same total', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServerReceiptLines(
              rideId: 'trp_s1',
              showTotal: true,
              loader: (_) async => ServerReceipt.tryParse(receiptOf(paidCard)),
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
    ...paidCard['trip'] as Json,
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
      expect(price(paidCard['trip'] as Json), '197,30 kr');
      for (final id in ['apple_pay', 'google_pay']) {
        expect(price(tripBy('Kort', id)), '197,30 kr', reason: id);
      }
    });
    test('the numbers do not agree: as before', () {
      for (final answer in notAgreed.values) {
        expect(price(answer['trip'] as Json), '217,00 kr');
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
    expect(price(paidCard['trip'] as Json), '197,30 kr');
    for (final (_, label, id) in notCards) {
      expect(price(tripBy(label, id)), '217,00 kr', reason: label);
    }
  });

  test('an early end: "You pay" is what the card pays', () {
    expect(
      TripDiscount.chargedOf(paidCard['trip'] as Json),
      const Money(19730, 'SEK'),
    );
    for (final MapEntry(key: name, value: answer) in notAgreed.entries) {
      expect(
        TripDiscount.chargedOf(answer['trip'] as Json),
        const Money(21700, 'SEK'),
        reason: name,
      );
    }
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
      ...receiptOf(paidCard),
      'appPaymentMethod': 'klarna',
    })!;
    expect(receipt.moveraCredit, isNull);
    expect(receipt.riderTotal, const Money(21700, 'SEK'));
  });

  group('on board', () {
    // T20: on board the here sheet's trip card says the price, as its
    // "Payment: …" line; read as the older panel's "Movera · …" line.
    String line(WidgetTester t) {
      final said = t
          .widget<Text>(find.byKey(const ValueKey('here-trip-payment')))
          .data!
          .replaceAll('\u00A0', ' ');
      final around = L10n.current.herePayment('\u0000').split('\u0000');
      return 'Movera · ${said.substring(around.first.length, said.length - around.last.length)}';
    }

    testWidgets('by card the promotion stays off; dropped at boarding = the '
        'full fare', (t) async {
      final server = ride.TripServer()..ask = null;
      final feed = ride.TripFeed();
      await ride.pumpRide(t, server, feed);
      final trip = paidCard['onBoard'] as Json;
      feed.send(more: {fareKey: trip['fare'], cardPriceKey: trip});
      await ride.settle(t);
      expect(line(t), 'Movera · Apple Pay · 197,30 kr');
      feed.send(
        more: {
          fareKey: trip['fare'],
          cardPriceKey: {
            ...trip,
            'cardPart': trip['fare'],
            'fareLines': [
              for (final l in trip['fareLines'] as List)
                if ((l as Map)['code'] != 'discount') l,
            ],
          },
        },
      );
      await ride.settle(t);
      expect(line(t), 'Movera · Apple Pay · 217,00 kr');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('the ride ends: what the card pays is remembered', (t) async {
      final feed = ride.TripFeed();
      await ride.pumpRide(t, ride.TripServer()..ask = null, feed);
      final trip = paidCard['trip'] as Json;
      feed.send(
        status: RideStatus.tripCompleted,
        more: {fareKey: trip['fare'], cardPriceKey: trip},
      );
      await ride.settle(t);
      expect(LastCompletedRide.charged, const Money(19730, 'SEK'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });

    testWidgets('the live trip and the opened ride use the server field', (
      t,
    ) async {
      // Opened again from the saved ride: right at once, before any answer.
      final feed = ride.TripFeed();
      await ride.pumpRide(
        t,
        ride.TripServer()..ask = null,
        feed,
        price: 217,
        cardOffMinor: RideProjection.toSnapshot(
          paidCard['onBoard'] as Json,
        )!.cardOffMinor,
      );
      expect(line(t), 'Movera · Apple Pay · 197,30 kr');
      // The next trip has no field: the full price.
      feed.send(more: {fareKey: (paidCard['onBoard'] as Json)['fare']});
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
        final trip = paidCard['onBoard'] as Json;
        feed.send(
          more: {fareKey: trip['fare'], cardPriceKey: tripBy(label, id)},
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
        paidWalletTip,
        3000,
        'Movera · Apple Pay 167,30 kr · Wallet 30,00 kr',
      ),
      (
        'mostly credit: no more off than the wallet leaves',
        paidMostlyWallet,
        21000,
        'Movera · Paid by wallet · 210,00 kr',
      ),
    ]) {
      testWidgets('promotion + $name', (t) async {
        final server = ride.TripServer()..ask = null;
        final feed = ride.TripFeed();
        await ride.pumpRide(t, server, feed, wallet: wallet);
        final trip = answer['onBoard'] as Json;
        feed.send(more: {fareKey: trip['fare'], cardPriceKey: trip});
        await ride.settle(t);
        expect(line(t), said);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 10));
      });
    }
  });

  for (final (method, trip, pays) in [
    ('Apple Pay', tripBy('Apple Pay', 'apple_pay'), 19730),
    ('Kort', paidCard['trip'] as Json, 19730),
    for (final MapEntry(key: name, value: answer) in notAgreed.entries)
      (name, answer['trip'] as Json, 21700),
    for (final (_, label, id) in notCards) (label, tripBy(label, id), 21700),
  ]) {
    test('Ride completed before the receipt is read, $method', () async {
      await RideSnapshotStore.save(
        RideProjection.toSnapshot(
          trip,
        )!.copyWith(status: RideStatus.tripInProgress),
      );
      AppScope.instance.ride.restoreFromBackend(
        RideStatus.tripInProgress,
        id: trip['tripId'] as String,
      );
      await ActiveRideController().markCompleted(
        RideStatus.tripCompleted,
        charged: Money.fromWire(trip['fare']),
        cardOffMinor: TripDiscount.cardOffOf(trip),
      );
      expect(LastCompletedRide.charged, Money(pays, 'SEK'));
      expect(
        const TripReceiptRepository().last()!.total,
        formatMoney(Money(pays, 'SEK')),
      );
    });
  }

  test('the live transport carries the numbers of the trip', () async {
    Future<RideRealtimeEvent> read(Json trip) async {
      final realtime = ApiRideRealtime(
        api: ApiClient(
          env: ride.liveEnv,
          client: MockClient(
            (_) async => http.Response.bytes(
              utf8.encode(jsonEncode(trip)),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
        pollInterval: const Duration(days: 1),
      );
      addTearDown(realtime.dispose);
      final id = trip['tripId'] as String;
      final events = <RideRealtimeEvent>[];
      final sub = realtime.subscribe(id).listen(events.add);
      addTearDown(sub.cancel);
      await realtime.reconnectAndResync(id);
      for (var i = 0; i < 200 && events.isEmpty; i++) {
        await pumpEventQueue();
      }
      return events.last;
    }

    final event = await read(paidWalletTip['onBoard'] as Json);
    expect(TripDiscount.cardOffOf(event.payload[cardPriceKey] as Map), 1970);
    final older = await read(cardWalletTipAnswer['onBoard'] as Json);
    expect(older.payload, isNot(contains(cardPriceKey)));
  });

  test('a ride opened again starts with the checked amount', () {
    final onBoard = RideProjection.toSnapshot(paidCard['onBoard'] as Json)!;
    final page = RideRestoreCoordinator().pageFor(onBoard);
    expect((page as WaitingForDriver).cardOffMinor, 1970);
    final booked = ApiReservationRepository.reservationOfTrip({
      ...paidCard['onBoard'] as Json,
      'scheduledPickupAt': '2026-12-22T09:00:00.000Z',
    });
    expect(ReservationLiveRide.pageFor(booked).cardOffMinor, 1970);
  });

  test('the summary of a ride opened again, before the receipt is read', () {
    LastCompletedRide.remember(
      RideProjection.toSnapshot(paidCard['trip'] as Json)!,
    );
    expect(
      const TripReceiptRepository().last()!.total,
      formatMoney(const Money(19730, 'SEK')),
    );
  });

  test('a new price or method on the saved ride drops the checked amount', () {
    final saved = RideProjection.toSnapshot(paidCard['trip'] as Json)!;
    expect(saved.cardOffMinor, 1970);
    expect(RideSnapshot.fromJson(saved.toJson())!.cardOffMinor, 1970);
    expect(saved.copyWith(savedAt: DateTime(2027)).cardOffMinor, 1970);
    expect(saved.copyWith(price: 250).cardOffMinor, 0);
    expect(saved.copyWith(paymentMethodId: 'cash').cardOffMinor, 0);
  });
}
