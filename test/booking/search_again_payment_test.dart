import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/booking/presentation/search_again_debt.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

/// "Search again" pays like Book now, after "No driver found" and after a
/// no-show: a new price is asked first, then the Apple Pay / Google Pay sheet
/// with that price, then the booking; the bank's check and a refused card as
/// on Choose a ride. Nothing paid = nothing sent, and the rider stays on the
/// ended ride with "Search again". Stand-in server only.
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
const _pickup = LatLng(59.3293, 18.0686);
const _drop = LatLng(59.3326, 18.0649);
const _fare = 25900;

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// The 402 of rideCard.ts / extraHold.ts.
http.Response _refusal(String reason) => _json(
  {
    'code': 'conflict',
    'message': 'm',
    'reason': reason,
    if (reason == 'payment_action_required')
      'details': ['paymentIntentId:pi_check1'],
    if (reason == 'price_changed_ask') 'details': ['fresh:29900 SEK'],
  },
  switch (reason) {
    'no_answer' => 500,
    'card_attempts_blocked' => 429,
    'price_changed_ask' => 409,
    _ => 402,
  },
);

class _Server {
  final trips = <Map<String, dynamic>>[];
  final keys = <String?>[];

  /// What happened, in order.
  final log = <String>[];

  /// The method each price was asked for.
  final quoteMethods = <Object?>[];

  /// The total of the next quotes.
  int total = _fare;

  /// `Quote.cardDebt`: the unpaid card rides, in öre.
  int? cardDebt;

  /// `Quote.walletDebt`: what the Movera balance owes, in öre.
  int? walletDebt;
  final refusals = <String>[];
  final checks = <String>[];
  final sheets = <Money>[];

  /// The phone's answers (none left: approved).
  final sheetAnswers = <({String? paymentMethodId, bool cancelled})>[];
  CardActionResult check = const CardActionSucceeded();
  bool walletReady = true;
  static int _n = 0;

  late final http.Client client = MockClient((request) async {
    final path = request.url.path;
    Map<String, dynamic> body() =>
        jsonDecode(request.body) as Map<String, dynamic>;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      final b = body();
      quoteMethods.add(b['paymentMethod']);
      return _json({
        'quotes': [
          {
            'quoteId': 'qte_again_${++_n}',
            'categoryId': 'economy',
            'total': {'amountMinor': total, 'currency': 'SEK'},
            'cardHold': {
              'amount': {'amountMinor': total * 12 ~/ 10, 'currency': 'SEK'},
            },
            if (cardDebt case final owed?)
              'cardDebt': {'amountMinor': owed, 'currency': 'SEK'},
            if (walletDebt case final owed?)
              'walletDebt': {'amountMinor': owed, 'currency': 'SEK'},
            'fareLines': <Object>[],
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String(),
            'pickup': b['pickup'],
            'dropoff': b['dropoff'],
            'stops': b['stops'],
          },
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/v1/trips') {
      final b = body();
      trips.add(b);
      keys.add(
        request.headers.entries
            .where((h) => h.key.toLowerCase() == 'idempotency-key')
            .firstOrNull
            ?.value,
      );
      log.add('POST ${b['paymentMethod']} ${b['paymentMethodId']}');
      if (refusals.isNotEmpty) return _refusal(refusals.removeAt(0));
      // rideCard.ts:122 placeCardHold.
      if (b['paymentMethod'] != 'cash' && b['paymentMethodId'] == null) {
        return _json({
          'code': 'invalid_request',
          'message': 'Choose a card first.',
          'reason': 'payment_method_required',
        }, 400);
      }
      return _json(_trip('trp_again_${trips.length}', b), 201);
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static Map<String, dynamic> _trip(String id, Map<String, dynamic> b) => {
    'tripId': id,
    'kind': 'live',
    'status': 'searching',
    'version': 1,
    'categoryId': 'economy',
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'pickup': b['pickup'],
    'dropoff': b['dropoff'],
    'stops': b['stops'] ?? <Object>[],
    'fare': {'amountMinor': _fare, 'currency': 'SEK'},
    'paymentMethod': b['paymentMethod'],
    'paymentMethodId': b['paymentMethodId'],
  };

  ApiClient api() => ApiClient(client: client, env: _live);
}

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.server);
  final _Server server;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    server.checks.add(paymentIntentId);
    server.log.add('bank check');
    return server.check;
  }
}

/// The app's booking with the phone's sheet and the bank's screen faked.
class _Booking extends BookingController {
  _Booking(this.server)
    : super(
        store: BookingRepository(
          coordinator: BookingCoordinator(api: server.api()),
        ),
      );
  final _Server server;

  @override
  CardActionConfirmer get cardActionConfirmer => _Confirmer(server);

  // The phone has Apple Pay / Google Pay set up.
  @override
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async => server.walletReady;

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        server.sheets.add(amount);
        server.log.add('sheet ${amount.amountMinor}');
        if (server.sheetAnswers.isNotEmpty) {
          return server.sheetAnswers.removeAt(0);
        }
        return (
          paymentMethodId: 'pm_sheet_${server.sheets.length}',
          cancelled: false,
        );
      };
}

RideSnapshot _snapshot(String id, String brand) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1',
  destinationAddress: 'Odenplan 2',
  pickupLat: _pickup.latitude,
  pickupLng: _pickup.longitude,
  destinationLat: _drop.latitude,
  destinationLng: _drop.longitude,
  rideType: 'Movera',
  categoryId: 'economy',
  price: _fare / 100,
  paymentMethod: brand,
  paymentMethodId: brand,
  rideId: id,
);

List<String> _texts(WidgetTester tester) => [
  for (final e in find.byType(Text).evaluate())
    ?((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()),
];

Future<void> _frames(WidgetTester tester, [int count = 30]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    SearchAgainDebt.debugRead = null;
    RiderOutstanding.reset();
  });

  /// The ride that ended, booked in this same app run.
  Future<void> bookEnded(BookingController booking, String brand) async {
    final quote = await booking.freshQuote(
      rideType: 'economy',
      pickupAddress: 'Sergels torg 1',
      destinationAddress: 'Odenplan 2',
      pickupLat: _pickup.latitude,
      pickupLng: _pickup.longitude,
      destinationLat: _drop.latitude,
      destinationLng: _drop.longitude,
    );
    Future<String> send() => booking.submitFinding(
      pickupAddress: 'Sergels torg 1',
      destinationAddress: 'Odenplan 2',
      pickupLat: _pickup.latitude,
      pickupLng: _pickup.longitude,
      destinationLat: _drop.latitude,
      destinationLng: _drop.longitude,
      rideType: 'economy',
      price: _fare / 100,
      quoteId: quote.id,
      quoteSignedPayload: quote.signedPayload,
      quoteExpiresAt: quote.expiresAt,
      quoteTotalMinor: quote.totalMinor,
      quoteCurrency: quote.currency,
      paymentMethod: brand,
    );
    await CardCheckedSend(booking.cardActionConfirmer).send(
      send,
      repeat: (id) {
        booking.useCardCheck(id);
        return send();
      },
    );
  }

  Future<_Server> open(
    WidgetTester tester,
    String place,
    String brand, {
    Future<void> Function(BookingController booking)? before,
    List<String> refusalsBefore = const [],
  }) async {
    phone(tester);
    final server = _Server()..refusals.addAll(refusalsBefore);
    final booking = _Booking(server);
    await before?.call(booking);
    final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
    addTearDown(realtime.dispose);
    final finding = place == 'no driver found';
    if (!finding) {
      await RideSnapshotStore.save(
        _snapshot(
          'trp_1',
          brand,
        ).copyWith(status: RideStatus.driverAssigned, savedAt: DateTime.now()),
      );
    }
    AppScope.instance.ride
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(
        finding ? RideStatus.findingDriver : RideStatus.driverAssigned,
        id: 'trp_1',
      )
      ..bookedCategoryId = 'economy'
      ..bookedPaymentMethodId = brand;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: const Scaffold(body: Text('home root')),
        ),
      ),
    );
    unawaited(
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => finding
              ? FindingDrivers(
                  pickupAddress: 'Sergels torg 1',
                  destinationAddress: 'Odenplan 2',
                  pickupPosition: _pickup,
                  destinationPosition: _drop,
                  rideType: 'Movera',
                  price: _fare / 100,
                  paymentMethod: brand,
                  paymentMethodId: brand,
                  realtime: realtime,
                  controller: FindingDriverController(
                    realtime: realtime,
                    api: server.api(),
                  ),
                  booking: booking,
                )
              : WaitingForDriver(
                  pickupAddress: 'Sergels torg 1',
                  destinationAddress: 'Odenplan 2',
                  pickupPosition: _pickup,
                  destinationPosition: _drop,
                  rideType: 'Movera',
                  price: _fare / 100,
                  paymentMethod: brand,
                  categoryId: 'economy',
                  realtime: realtime,
                  booking: booking,
                ),
        ),
      ),
    );
    await _frames(tester, 10);
    if (finding) {
      realtime.emit(RideStatus.noDriverFound);
    } else {
      for (final step in [
        RideStatus.driverArriving,
        RideStatus.driverWaiting,
        RideStatus.noShow,
      ]) {
        realtime.emit(
          step,
          latitude: _pickup.latitude,
          longitude: _pickup.longitude,
        );
        await _frames(tester, 6);
      }
    }
    await _frames(tester, 15);
    expect(find.text('Search again'), findsOneWidget, reason: 'set-up');
    server.trips.clear();
    server.keys.clear();
    server.log.clear();
    return server;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        _texts(tester),
        isNot(contains(L10n.current.rebookFailed)),
        reason: '"We could not request a new ride"',
      );
    }
  }

  Future<void> tapAgain(WidgetTester tester) async {
    await tester.tap(find.text('Search again'));
    await settle(tester);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  /// The ended ride is still there and nothing was booked.
  void stays(WidgetTester tester) {
    expect(find.text('Search again'), findsOneWidget);
    expect(find.text('home root'), findsNothing);
  }

  void searches(WidgetTester tester) {
    expect(find.byType(FindingDrivers), findsOneWidget);
    expect(find.text('Search again'), findsNothing);
  }

  /// The Movera balance's line, as on Choose your ride.
  Finder balanceLine(int minor) =>
      find.text(L10n.current.quoteDebtLine(formatMoney(Money(minor, 'SEK'))));

  /// The unpaid card rides' line, as on Choose your ride.
  Finder cardLine(int minor) => find.text(
    L10n.current.cardDebtQuoteLine(formatMoney(Money(minor, 'SEK'))),
  );

  Finder yes() => find.byWidgetPredicate(
    (w) => switch (w.key) {
      ValueKey<String>(:final value) => value.endsWith('-price-accept'),
      _ => false,
    },
  );

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  for (final place in ['no driver found', 'no-show']) {
    group('Search again after $place', () {
      for (final (brand, log) in [
        ('cash', ['POST cash null']),
        ('card:pm_visa', ['POST card pm_visa']),
        ('apple', ['sheet 25900', 'POST apple_pay pm_sheet_1']),
        ('google_pay', ['sheet 25900', 'POST google_pay pm_sheet_1']),
      ]) {
        testWidgets('$brand: ${log.join(', ')}', (tester) async {
          final server = await open(tester, place, brand);
          await tapAgain(tester);
          expect(server.log, log);
          // The new-price question shows no hold, so none is named.
          expect(server.trips.single, isNot(contains('cardHoldShown')));
          searches(tester);
          await close(tester);
        });
      }

      testWidgets('the price rose: asked first, then the sheet with it', (
        tester,
      ) async {
        final server = await open(tester, place, 'apple');
        server.total = 27900;
        await tapAgain(tester);
        expect(yes(), findsOneWidget);
        expect(server.log, isEmpty);
        await tester.tap(yes());
        await settle(tester);
        expect(server.log, ['sheet 27900', 'POST apple_pay pm_sheet_1']);
        expect(server.trips.single['priceAccepted'], isTrue);
        await close(tester);
      });

      testWidgets('the server asks a higher price: a sheet with that price', (
        tester,
      ) async {
        final server = await open(tester, place, 'apple');
        server.refusals.add('price_changed_ask');
        await tapAgain(tester);
        await tester.tap(yes());
        await settle(tester);
        expect(server.log, [
          'sheet 25900',
          'POST apple_pay pm_sheet_1',
          'sheet 29900',
          'POST apple_pay pm_sheet_2',
        ]);
        searches(tester);
        await close(tester);
      });

      for (final brand in ['card:pm_visa', 'apple']) {
        testWidgets('$brand, an unpaid ride: nothing is ordered before its '
            'line was shown', (tester) async {
          final server = await open(tester, place, brand);
          server.cardDebt = 5000;
          await tapAgain(tester);
          expect(server.log, isEmpty);
          stays(tester);
          expect(cardLine(5000), findsOneWidget);
          await tapAgain(tester);
          expect(server.trips, hasLength(1));
          searches(tester);
          await close(tester);
        });
      }

      testWidgets('an unpaid ride: the payment choice says it too', (
        tester,
      ) async {
        final server = await open(tester, place, 'card:pm_visa');
        server
          ..cardDebt = 5000
          ..refusals.add('payment_declined');
        await tapAgain(tester);
        if (server.trips.isEmpty) await tapAgain(tester);
        await tapKey(tester, 'declined-change');
        // Above Confirm for a picked method that takes it.
        final page = tester.widget<PaymentScreenPage>(
          find.byType(PaymentScreenPage),
        );
        final line = page.confirm!.debtLine!;
        expect(line('card:pm_other'), isNotNull);
        expect(line('apple'), isNotNull);
        expect(line('cash'), isNull);
        await close(tester);
      });

      testWidgets(
        'an unpaid ride the wallet knows: its line at once, one tap',
        (tester) async {
          SearchAgainDebt.debugRead = (_) async => const Money(5000, 'SEK');
          final server = await open(tester, place, 'card:pm_visa');
          server.cardDebt = 5000;
          expect(cardLine(5000), findsOneWidget);
          expect(
            tester.getBottomLeft(cardLine(5000)).dy,
            lessThan(tester.getTopLeft(find.text('Search again')).dy),
          );
          await tapAgain(tester);
          expect(server.log, ['POST card pm_visa']);
          await close(tester);
        },
      );

      testWidgets(
        'it is another amount now: shown before anything is ordered',
        (tester) async {
          SearchAgainDebt.debugRead = (_) async => const Money(5000, 'SEK');
          final server = await open(tester, place, 'card:pm_visa');
          server
            ..cardDebt = 8000
            ..total = 27900;
          await tapAgain(tester);
          expect(server.log, isEmpty);
          // The price is asked with the tap that orders, not twice.
          expect(yes(), findsNothing);
          expect(cardLine(5000), findsNothing);
          expect(cardLine(8000), findsOneWidget);
          await tapAgain(tester);
          await tester.tap(yes());
          await settle(tester);
          expect(server.log, ['POST card pm_visa']);
          await close(tester);
        },
      );

      testWidgets('it is paid by now: ordered at once', (tester) async {
        SearchAgainDebt.debugRead = (_) async => const Money(5000, 'SEK');
        final server = await open(tester, place, 'card:pm_visa');
        await tapAgain(tester);
        expect(server.log, ['POST card pm_visa']);
        await close(tester);
      });

      testWidgets('the wallet cannot be read: only the quote says it', (
        tester,
      ) async {
        SearchAgainDebt.debugRead = (_) async => throw StateError('no answer');
        final server = await open(tester, place, 'card:pm_visa');
        expect(cardLine(5000), findsNothing);
        server.cardDebt = 5000;
        await tapAgain(tester);
        expect(server.log, isEmpty);
        expect(cardLine(5000), findsOneWidget);
        await close(tester);
      });

      testWidgets('a blocked rider only goes Home: no line', (tester) async {
        SearchAgainDebt.debugRead = (_) async => const Money(5000, 'SEK');
        await open(tester, place, 'card:pm_visa');
        RiderModeration.current.value = const RiderModeration(
          level: ModerationLevel.banned,
        );
        addTearDown(() => RiderModeration.current.value = RiderModeration.none);
        await tester.pump();
        expect(find.text('Search again'), findsNothing);
        expect(cardLine(5000), findsNothing);
        await close(tester);
      });

      testWidgets('an unpaid ride, paid in the car: no line, one tap', (
        tester,
      ) async {
        var reads = 0;
        SearchAgainDebt.debugRead = (_) async {
          reads++;
          return const Money(5000, 'SEK');
        };
        final server = await open(tester, place, 'cash');
        server.cardDebt = 5000;
        expect(cardLine(5000), findsNothing);
        expect(reads, 0);
        await tapAgain(tester);
        expect(server.log, ['POST cash null']);
        await close(tester);
      });

      for (final brand in ['cash', 'card:pm_visa']) {
        testWidgets('$brand, the balance owes: nothing is ordered before its '
            'line was shown', (tester) async {
          final server = await open(tester, place, brand);
          server.walletDebt = 6500;
          await tapAgain(tester);
          expect(server.log, isEmpty);
          expect(balanceLine(6500), findsOneWidget);
          await tapAgain(tester);
          expect(server.trips, hasLength(1));
          searches(tester);
          await close(tester);
        });

        testWidgets('$brand, the balance owes, known: its line at once', (
          tester,
        ) async {
          RiderOutstanding.current.value = const RiderOutstanding(
            byCurrency: [Money(6500, 'SEK'), Money(700, 'EUR')],
          );
          final server = await open(tester, place, brand);
          server.walletDebt = 6500;
          expect(balanceLine(6500), findsOneWidget);
          await tapAgain(tester);
          expect(server.trips, hasLength(1));
          await close(tester);
        });
      }

      testWidgets('sheet closed: nothing sent, the ended ride stays', (
        tester,
      ) async {
        final server = await open(tester, place, 'apple');
        server.sheetAnswers.add((paymentMethodId: null, cancelled: true));
        await tapAgain(tester);
        expect(server.log, ['sheet 25900']);
        stays(tester);
        expect(find.byKey(const ValueKey('declined-sheet')), findsNothing);
        await tapAgain(tester);
        expect(server.log, [
          'sheet 25900',
          'sheet 25900',
          'POST apple_pay pm_sheet_2',
        ]);
        searches(tester);
        await close(tester);
      });

      testWidgets('sheet failed: declined, nothing sent', (tester) async {
        final server = await open(tester, place, 'apple');
        server.sheetAnswers.add((paymentMethodId: null, cancelled: false));
        await tapAgain(tester);
        expect(server.trips, isEmpty);
        expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
        await tapKey(tester, 'declined-close');
        stays(tester);
        await close(tester);
      });

      testWidgets('Apple Pay not ready: the payment choice, nothing sent', (
        tester,
      ) async {
        final server = await open(tester, place, 'apple');
        server.walletReady = false;
        await tapAgain(tester);
        expect(find.byType(PaymentScreenPage), findsOneWidget);
        expect(server.log, isEmpty);
        await tapKey(tester, 'payment-screen-close');
        stays(tester);
        await close(tester);
      });

      testWidgets('bank check: sent once more with the checked hold', (
        tester,
      ) async {
        final server = await open(tester, place, 'card:pm_visa');
        server.refusals.add('payment_action_required');
        await tapAgain(tester);
        expect(server.log, [
          'POST card pm_visa',
          'bank check',
          'POST card pi_check1',
        ]);
        expect(server.keys.toSet(), hasLength(2));
        searches(tester);
        await close(tester);
      });

      testWidgets('bank check closed: the ended ride stays', (tester) async {
        final server = await open(tester, place, 'card:pm_visa');
        server
          ..refusals.add('payment_action_required')
          ..check = const CardActionCancelledByRider();
        await tapAgain(tester);
        expect(server.log, ['POST card pm_visa', 'bank check']);
        stays(tester);
        await close(tester);
      });

      testWidgets('card refused: another method, then Search again with it', (
        tester,
      ) async {
        final server = await open(tester, place, 'card:pm_visa');
        server.refusals.add('payment_declined');
        await tapAgain(tester);
        expect(server.log, ['POST card pm_visa']);
        expect(find.byKey(const ValueKey('declined-sheet')), findsOneWidget);
        await tapKey(tester, 'declined-change');
        expect(find.byType(PaymentScreenPage), findsOneWidget);
        await tapKey(tester, 'payment-row-cash');
        await tapKey(tester, 'payment-switch-confirm');
        await settle(tester);
        stays(tester);
        await tapAgain(tester);
        expect(server.log, ['POST card pm_visa', 'POST cash null']);
        // Each price was asked for the method it is booked with.
        expect(server.quoteMethods, ['card', 'cash']);
        searches(tester);
        await close(tester);
      });

      testWidgets('too many tries: its text, then Pay in car', (tester) async {
        final server = await open(tester, place, 'card:pm_visa');
        // The app reads a 429 twice before it believes it.
        server.refusals.addAll([
          'card_attempts_blocked',
          'card_attempts_blocked',
        ]);
        await tapAgain(tester);
        expect(
          find.byKey(const ValueKey('card-attempts-blocked')),
          findsOneWidget,
        );
        await tapKey(tester, 'card-attempts-blocked-pay-in-car');
        stays(tester);
        await tapAgain(tester);
        expect(server.log.last, 'POST cash null');
        await close(tester);
      });

      testWidgets('the sheet of the ended ride is not used again', (
        tester,
      ) async {
        final server = await open(
          tester,
          place,
          'apple',
          before: (booking) async {
            const fare = Money(_fare, 'SEK');
            booking.useWalletSheetPaymentMethod('apple_pay', 'pm_old', fare);
            await bookEnded(booking, 'apple');
            expect(
              booking.walletPaymentMethodFits('apple_pay', fare),
              isFalse,
              reason: 'booked: the sheet is forgotten',
            );
          },
        );
        await tapAgain(tester);
        expect(server.log, ['sheet 25900', 'POST apple_pay pm_sheet_1']);
        await close(tester);
      });

      // One ride per hold on the server (trips_payment_intent_once).
      for (final (brand, id) in [
        ('card:pm_visa', 'pm_visa'),
        ('apple', 'pm_sheet_1'),
      ]) {
        testWidgets('$brand: the hold of the ended ride is never sent', (
          tester,
        ) async {
          final server = await open(
            tester,
            place,
            brand,
            refusalsBefore: ['payment_action_required'],
            // The ended ride was booked with its checked hold, pi_check1.
            before: (booking) => bookEnded(booking, brand),
          );
          expect(server.checks, ['pi_check1'], reason: 'set-up');
          await tapAgain(tester);
          expect(server.trips.single['paymentMethodId'], id);
          expect(jsonEncode(server.trips.single), isNot(contains('pi_')));
          searches(tester);
          await close(tester);
        });
      }
    });
  }

  testWidgets('no answer: the same request again, no second sheet', (
    tester,
  ) async {
    final server = await open(tester, 'no driver found', 'apple');
    server.refusals.addAll(['no_answer', 'no_answer']);
    await tapAgain(tester);
    expect(find.text(L10n.current.bookingUncertain), findsOneWidget);
    await tapAgain(tester);
    expect(server.sheets, hasLength(1));
    expect(server.trips, hasLength(3));
    expect(server.keys.toSet(), hasLength(1));
    expect(server.trips.map(jsonEncode).toSet(), hasLength(1));
    searches(tester);
    await close(tester);
  });
}
