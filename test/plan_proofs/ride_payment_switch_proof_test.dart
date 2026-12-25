// W2 switch openers (finding drivers, driver on the way, in trip): the
// method comes from the server projection; cash -> card never reads as
// "pay the driver"; the current method is an app brand and the price is
// what the rider pays now; a stale or network answer reads the ride again;
// nothing opens once the ride has ended.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

PaymentScreenController _sheet(RideMethods methods) => PaymentScreenController(
  defaults: ProfilePaymentDefaultController(
    repository: FakeDefaults(),
    legacy: MemoryDefaultPaymentStore('cash'),
    offer: (m) async => MethodOffer.available,
    cards: () async => const [visa],
    platform: () => TargetPlatform.iOS,
    clock: () => paymentNow,
  ),
  cards: SavedCardsController(store: MemorySavedCardsStore(const [visa])),
  offer: (m) async => MethodOffer.available,
  shownBalance: () async => null,
  loadBusiness: () async => false,
  saveBusiness: (_) async {},
  platform: () => TargetPlatform.iOS,
  clock: () => paymentNow,
  ride: () => methods,
);

/// A server: GET answers [serverRide]; PATCH answers [patch] (status, body).
class _Server {
  _Server(this.serverRide);
  Map<String, Object?> serverRide;
  (int, Map<String, Object?>) Function(Map<String, dynamic> body)? patch;
  final gets = <String>[];
  final patches = <Map<String, dynamic>>[];

  ApiClient get api => ApiClient(
    env: _live,
    client: MockClient((request) async {
      if (request.method == 'GET') {
        gets.add(request.url.path);
        return _json({'projection': serverRide}, 200);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      patches.add(body);
      final answer =
          patch?.call(body) ??
          (
            200,
            {
              'projection': {...serverRide, ...body, 'version': 9},
            },
          );
      return _json(answer.$2, answer.$1);
    }),
  );
}

http.Response _json(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Future<BuildContext> _host(WidgetTester tester) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return ctx;
}

/// Money, tests only (worker 5, 2026-12-22), row 7: a booked ride is
/// moved to a card while the real Payment page is open. Stand-in server only.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  List<String> texts() => [
    for (final e in find.byType(Text).evaluate())
      ?((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()),
  ];

  Future<({Future<void> done})> open(
    WidgetTester tester,
    _Server server,
    RidePaymentMethod method,
  ) async {
    final session = RideSession()..rideId = 'trp_1';
    final api = server.api;
    final ctx = await _host(tester);
    final done = changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(21700, 'SEK'),
      reread: () => method.reread(api, 'trp_1', session: session),
      loadMethods: (current) async => RideMethods(
        selectable: ['cash', 'card:pm_visa', 'apple'],
        current: current,
      ),
      controller: _sheet,
      switcher: PaymentSwitchController(
        api: api,
        session: session,
        walletSheet: FakePlatformPaySheet(),
      ),
    );
    await tester.pumpAndSettle();
    return (done: done);
  }

  testWidgets('row 7: another phone moved the ride to a card while this page '
      'is open: the page then shows the card as the method, Pay in car is '
      'locked', (tester) async {
    final server = _Server({
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': 'cash',
    });
    server.patch = (_) =>
        (409, {'code': 'version_mismatch', 'message': 'changed'});
    final method = RidePaymentMethod(label: 'Cash');
    final page = await open(tester, server, method);
    server.serverRide = {
      'tripId': 'trp_1',
      'version': 5,
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_visa',
    };
    await tester.tap(find.byKey(const ValueKey('payment-row-apple')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    debugPrint('ROW 7 page: ${texts()}');
    expect(method.value, 'card:pm_visa', reason: 'set-up: read again');
    expect(find.byKey(const ValueKey('payment-switch-error')), findsOneWidget);
    final locked = find
        .byKey(const ValueKey('payment-locked-cash'))
        .evaluate()
        .length;
    final said = find.text(L10n.current.rideJustChanged).evaluate().length;
    Navigator.of(
      tester.element(find.byKey(const ValueKey('payment-switch-error'))),
    ).pop();
    await tester.pumpAndSettle();
    await page.done;
    expect(locked, 1);
    expect(said, 1);
  });

  testWidgets('the news comes while the page is open and nothing was sent: '
      'the card is the method, Pay in car is locked, and it says so', (
    tester,
  ) async {
    final server = _Server({
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': 'cash',
    });
    final method = RidePaymentMethod(label: 'Cash');
    final page = await open(tester, server, method);
    expect(find.byKey(const ValueKey('payment-locked-cash')), findsNothing);
    method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_visa'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    expect(find.text(L10n.current.rideJustChanged), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pump(const Duration(seconds: 2));
    expect(server.patches, isEmpty, reason: 'the same method: no change');
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
    await tester.pumpAndSettle();
    await page.done;
    expect(method.value, 'card:pm_visa');
  });

  test('a card named without its id keeps the card known here', () {
    final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
    method.observeLive({'paymentMethod': 'card'});
    expect(method.value, 'card:pm_visa');
    method.observeLive({'paymentMethod': 'apple_pay'});
    expect(method.value, 'apple');
  });

  // contract.json#cardPayments.holdShown + 0.18.247 switchCardHold.
  group('the card hold of a change of method', () {
    const named = {
      'amount': {'amountMinor': 26040, 'currency': 'SEK'},
    };
    Map<String, Object?> ride({bool hold = true}) => {
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': 'cash',
      if (hold) 'switchCardHold': named,
    };
    final line = find.byKey(const ValueKey('card-hold-shown'));

    Future<void> confirm(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    Future<void> pick(WidgetTester tester, String brand) async {
      await tester.tap(find.byKey(ValueKey('payment-row-$brand')));
      await tester.pumpAndSettle();
    }

    testWidgets('said before Confirm, for a card and Apple Pay, not for Pay '
        'in car; sent with the change', (tester) async {
      final server = _Server(ride());
      final page = await open(tester, server, RidePaymentMethod(label: 'Cash'));
      expect(line, findsNothing);
      await pick(tester, 'apple');
      expect(line, findsOneWidget);
      await pick(tester, 'cash');
      expect(line, findsNothing);
      await pick(tester, 'card:pm_visa');
      expect(tester.widget<Text>(line).data, contains('260,40'));
      await confirm(tester);
      await page.done;
      expect(server.patches.single, {
        'expectedVersion': 4,
        'paymentMethod': 'card',
        'paymentMethodId': 'pm_visa',
        'cardHoldShown': {'amountMinor': 26040, 'currency': 'SEK'},
      });
    });

    testWidgets("today's server names none: no amount is shown or sent", (
      tester,
    ) async {
      final server = _Server(ride(hold: false));
      final page = await open(tester, server, RidePaymentMethod(label: 'Cash'));
      await pick(tester, 'card:pm_visa');
      expect(line, findsNothing);
      await confirm(tester);
      await page.done;
      expect(server.patches.single.containsKey('cardHoldShown'), isFalse);
    });

    testWidgets('the hold is higher now: the new amount is shown, asked '
        'again, and the next Confirm sends it', (tester) async {
      final server = _Server(ride());
      server.patch = (body) =>
          (body['cardHoldShown'] as Map)['amountMinor'] == 30000
          ? (
              200,
              {
                'projection': {...ride(), ...body, 'version': 5},
              },
            )
          : (
              409,
              {
                'code': 'conflict',
                'message': 'changed',
                'reason': 'card_hold_changed',
                'details': ['cardHold:30000'],
              },
            );
      final method = RidePaymentMethod(label: 'Cash');
      final page = await open(tester, server, method);
      await pick(tester, 'card:pm_visa');
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(L10n.current.cardHoldChanged), findsOneWidget);
      expect(tester.widget<Text>(line).data, contains('300,00'));
      expect(method.value, 'cash');
      expect(server.patches, hasLength(1));
      await confirm(tester);
      await page.done;
      expect(server.patches, hasLength(2));
      expect(method.value, 'card:pm_visa');
    });

    test('after the bank check the same amount goes again', () async {
      final server = _Server(ride());
      server.patch = (body) => body['paymentMethodId'] == 'pi_1'
          ? (
              200,
              {
                'projection': {...ride(), 'version': 5},
              },
            )
          : (
              402,
              {
                'code': 'conflict',
                'message': 'check',
                'reason': 'payment_action_required',
                'details': ['paymentIntentId:pi_1'],
              },
            );
      await PaymentSwitchController(
        api: server.api,
        confirmer: _Checked(),
      ).switchTo(
        tripId: 'trp_1',
        brand: 'card:pm_visa',
        cardHoldShown: const Money(26040, 'SEK'),
      );
      expect(server.patches.map((b) => b['cardHoldShown']), [
        {'amountMinor': 26040, 'currency': 'SEK'},
        {'amountMinor': 26040, 'currency': 'SEK'},
      ]);
    });
  });

  // Contract 0.18.277 cardPayments.bookedToPayInCar (owner 2026-12-24).
  group('a ride booked for later by card, Apple Pay or Google Pay may be '
      'changed to pay in the car until the time the server names', () {
    final locked = find.byKey(const ValueKey('payment-locked-cash'));
    Map<String, Object?> ride({Duration? until, String method = 'card'}) => {
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': method,
      if (method == 'card') 'paymentMethodId': 'pm_visa',
      if (until != null)
        'payInCarUntil': DateTime.now().toUtc().add(until).toIso8601String(),
    };
    Future<void> pickCash(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }

    for (final (label, brand, method) in const [
      ('Visa', 'card:pm_visa', 'card'),
      ('Apple Pay', 'apple', 'apple_pay'),
    ]) {
      testWidgets('$label: Pay in car is not locked; one change is sent and '
          'the ride is paid in the car', (tester) async {
        final server = _Server(
          ride(until: const Duration(hours: 5), method: method),
        );
        server.patch = (_) => (
          200,
          {
            'projection': {
              'tripId': 'trp_1',
              'version': 5,
              'paymentMethod': 'cash',
            },
          },
        );
        final chosen = RidePaymentMethod(label: label, id: brand);
        final page = await open(tester, server, chosen);
        expect(locked, findsNothing);
        await pickCash(tester);
        await page.done;
        expect(server.patches.single, {
          'expectedVersion': 4,
          'paymentMethod': 'cash',
        });
        expect(chosen.paidInCar, isTrue);
      });
    }

    for (final (name, until) in const [
      ('names no time (a ride now, or an older server)', null),
      ('named a time that has passed', Duration(minutes: -1)),
    ]) {
      testWidgets('the server $name: Pay in car is locked', (tester) async {
        final server = _Server(ride(until: until));
        final page = await open(
          tester,
          server,
          RidePaymentMethod(label: 'Visa', id: 'card:pm_visa'),
        );
        expect(locked, findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
        await tester.pumpAndSettle();
        await page.done;
        expect(server.patches, isEmpty);
      });
    }

    testWidgets('she owes too much: the words of a booking, the card stays', (
      tester,
    ) async {
      final server = _Server(ride(until: const Duration(hours: 5)));
      server.patch = (_) => (
        409,
        {
          'code': 'conflict',
          'message': 'm',
          'reason': 'rider_debt_above_max',
          'details': ['debt:31000 SEK', 'max:30000 SEK'],
        },
      );
      final chosen = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
      final page = await open(tester, server, chosen);
      await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          L10n.current.riderDebtAboveMax(
            formatMoney(const Money(31000, 'SEK')),
          ),
        ),
        findsOneWidget,
      );
      expect(chosen.value, 'card:pm_visa');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
      await tester.pumpAndSettle();
      await page.done;
    });

    test('changed on her other phone: newer news "cash" is taken, news of '
        'the same or an older version is not', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa')
        ..observeProjection(ride());
      for (final version in [3, 4]) {
        method.observeLive({
          'tripId': 'trp_1',
          'paymentMethod': 'cash',
          'version': version,
        });
        expect(method.value, 'card:pm_visa');
      }
      method.observeLive({
        'tripId': 'trp_1',
        'paymentMethod': 'cash',
        'version': 5,
      });
      expect(method.value, 'cash');
    });
  });
}

class _Checked implements CardActionConfirmer {
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async =>
      const CardActionSucceeded();
}
