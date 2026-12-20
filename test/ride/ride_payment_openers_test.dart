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
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/confirm_change_button.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';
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

Future<void> _pickAndConfirm(WidgetTester tester, String brand) async {
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('payment-row-$brand')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  group('RidePaymentMethod (server projection, app brand)', () {
    test('the projection decides: card + pm, Apple Pay, Google Pay, cash', () {
      expect(
        RidePaymentMethod.brandOf({
          'projection': {'paymentMethod': 'card', 'paymentMethodId': 'pm_1'},
        }),
        'card:pm_1',
      );
      expect(
        RidePaymentMethod.brandOf({'paymentMethod': 'apple_pay'}),
        'apple',
      );
      expect(
        RidePaymentMethod.brandOf({
          'ride': {'paymentMethod': 'google_pay'},
        }),
        'google_pay',
      );
      expect(RidePaymentMethod.brandOf({'paymentMethod': 'cash'}), 'cash');
      expect(RidePaymentMethod.brandOf({'version': 3}), isNull);
      final m = RidePaymentMethod(label: 'Cash');
      expect(m.observeProjection({'version': 3}), isFalse);
      expect(m.value, 'cash');
    });

    test('booked value: the id wins, any Pay in car name reads cash', () {
      expect(RidePaymentMethod.initialBrand('Visa', 'card:pm_1'), 'card:pm_1');
      expect(RidePaymentMethod.initialBrand('x', 'apple_pay'), 'apple');
      expect(
        RidePaymentMethod.initialBrand(L10n.current.payCash, null),
        'cash',
      );
      expect(RidePaymentMethod.initialBrand('Cash', null), 'cash');
    });

    test('cash -> card never reads as pay in car / "pay the driver"', () {
      final m = RidePaymentMethod(label: 'Cash');
      expect(isCashPayment(m.label), isTrue);
      m.observeProjection({'paymentMethod': 'card', 'paymentMethodId': 'pm'});
      expect(isCashPayment(m.label), isFalse);
      expect(paymentLabelFor(m.label), L10n.current.payCard);
      m.observeProjection({'paymentMethod': 'apple_pay'});
      expect(isCashPayment(m.label), isFalse);
      expect(paymentLabelFor(m.labels.value), 'Apple Pay');
      m.value = 'google_pay';
      expect(paymentLabelFor(m.labels.value), 'Google Pay');
    });
  });

  test('bookedRideMethods: the zone offer, the platform wallet, the cards; '
      'the current method always listed', () async {
    Future<MethodOffer> offer(String m) async =>
        m == 'google_pay' ? MethodOffer.off : MethodOffer.available;
    final ios = await bookedRideMethods(
      current: 'cash',
      offer: offer,
      cards: () async => const [visa],
      walletReady: (_) async => true,
      platform: TargetPlatform.iOS,
      web: false,
    );
    expect(ios.selectable, ['cash', 'apple', 'card:pm_visa']);
    expect(ios.current, 'cash');
    final android = await bookedRideMethods(
      current: 'google_pay',
      offer: offer,
      cards: () async => const [],
      walletReady: (_) async => true,
      platform: TargetPlatform.android,
      web: false,
    );
    expect(android.selectable, ['google_pay', 'cash']);
    final unreadable = await bookedRideMethods(
      current: 'cash',
      offer: (_) async => throw StateError('no config'),
      cards: () async => const [],
    );
    expect(unreadable.selectable, ['cash']);
  });

  testWidgets('the list starts from the server method (read first); the '
      'switch takes the server answer', (tester) async {
    final server = _Server({
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_visa',
    });
    final method = RidePaymentMethod(label: 'Cash');
    final session = RideSession();
    final api = server.api;
    RideMethods? listed;
    final ctx = await _host(tester);
    final done = changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(17900, 'SEK'),
      reread: () => method.reread(api, 'trp_1', session: session),
      loadMethods: (current) async => listed = RideMethods(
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
    expect(server.gets, ['/api/v1/trips/trp_1']);
    expect(listed!.current, 'card:pm_visa');
    // A card ride: Pay in car is locked.
    expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    await _pickAndConfirm(tester, 'apple');
    await done;
    expect(server.patches.single, {
      'expectedVersion': 4,
      'paymentMethod': 'apple_pay',
      'paymentMethodId': 'pm_fake_wallet',
    });
    expect(method.value, 'apple');
  });

  testWidgets('the wallet sheet gets the price the rider pays now', (
    tester,
  ) async {
    final server = _Server({'tripId': 'trp_1', 'paymentMethod': 'cash'});
    final api = server.api;
    final sheet = FakePlatformPaySheet();
    final method = RidePaymentMethod(label: 'Cash');
    final ctx = await _host(tester);
    final done = changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(15550, 'SEK'),
      reread: () => method.reread(api, 'trp_1'),
      loadMethods: (c) async =>
          RideMethods(selectable: ['cash', 'apple'], current: c),
      controller: _sheet,
      switcher: PaymentSwitchController(api: api, walletSheet: sheet),
    );
    await _pickAndConfirm(tester, 'apple');
    await done;
    expect(sheet.calls.single.amount, const Money(15550, 'SEK'));
    expect(method.value, 'apple');
  });

  for (final (name, status, body) in [
    ('stale', 409, <String, Object?>{'code': 'version_mismatch'}),
    ('network', 0, <String, Object?>{}),
  ]) {
    testWidgets('$name answer: the ride is read again, its method shown', (
      tester,
    ) async {
      final server = _Server({'tripId': 'trp_1', 'paymentMethod': 'cash'});
      var reads = 0;
      final api = server.api;
      final method = RidePaymentMethod(label: 'Cash');
      final failing = ApiClient(
        env: _live,
        client: MockClient((request) async {
          if (status == 0) throw http.ClientException('offline');
          return _json(body, status);
        }),
      );
      final ctx = await _host(tester);
      final done = changeRidePayment(
        ctx,
        tripId: 'trp_1',
        method: method,
        price: const Money(100, 'SEK'),
        reread: () async {
          reads++;
          // Meanwhile the server took card (another device).
          if (reads > 1) {
            server.serverRide = {
              'tripId': 'trp_1',
              'paymentMethod': 'card',
              'paymentMethodId': 'pm_visa',
            };
          }
          return method.reread(api, 'trp_1');
        },
        loadMethods: (c) async =>
            RideMethods(selectable: ['cash', 'card:pm_visa'], current: c),
        controller: _sheet,
        switcher: PaymentSwitchController(api: failing),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(method.value, 'card:pm_visa');
      expect(
        find.byKey(const ValueKey('payment-switch-error')),
        findsOneWidget,
      );
      // Close the page: nothing more is sent.
      await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
      await tester.pumpAndSettle();
      await done;
      expect(method.value, 'card:pm_visa');
    });
  }

  testWidgets('S4: the first read failed and the method is only a label: '
      'Pay in car is locked', (tester) async {
    final server = _Server({'tripId': 'trp_1'});
    final method = RidePaymentMethod(label: 'Visa •••• 4242');
    expect(method.isBrand, isFalse);
    final ctx = await _host(tester);
    final done = changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(100, 'SEK'),
      reread: () async => false,
      loadMethods: (c) async =>
          RideMethods(selectable: [c, 'cash', 'card:pm_visa'], current: c),
      controller: _sheet,
      switcher: PaymentSwitchController(api: server.api),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
    await tester.pumpAndSettle();
    await done;
  });

  testWidgets('an ended ride: nothing opens, nothing is read or sent', (
    tester,
  ) async {
    final server = _Server({'tripId': 'trp_1', 'paymentMethod': 'cash'});
    final api = server.api;
    final method = RidePaymentMethod(label: 'Cash');
    final ctx = await _host(tester);
    await changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(100, 'SEK'),
      ended: () => true,
      reread: () => method.reread(api, 'trp_1'),
      loadMethods: (c) async => RideMethods(selectable: [c], current: c),
      controller: _sheet,
      switcher: PaymentSwitchController(api: api),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmChangeButton), findsNothing);
    expect(server.gets, isEmpty);
    expect(server.patches, isEmpty);
    await changeRidePayment(
      ctx,
      tripId: null,
      method: method,
      price: null,
      reread: () => method.reread(api, 'trp_1'),
    );
    expect(server.gets, isEmpty);
  });

  testWidgets('N2: the switch cannot load: the usual no-connection words, '
      'nothing opens', (tester) async {
    final ctx = await _host(tester);
    final ok = await loadPaySwitch(
      ctx,
      () async => throw StateError('offline'),
    );
    await tester.pump();
    expect(ok, isFalse);
    expect(find.text(L10n.current.apiUnreachable), findsOneWidget);
    expect(await loadPaySwitch(ctx, () async {}), isTrue);
  });
}
