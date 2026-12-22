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
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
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

/// Money, tests only (worker 5, 2026-12-22), rows 2 and 7: a booked ride is
/// moved to a card on the real Payment page. Stand-in server only.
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

  // contract.json#cardPayments.holdShown: "above the confirm button
  // (booking), on an added stop and on a payment switch".
  testWidgets('row 2: the card hold is said before she moves the ride to a '
      'card', (tester) async {
    final server = _Server({
      'tripId': 'trp_1',
      'version': 4,
      'paymentMethod': 'cash',
      'fare': {'amountMinor': 21700, 'currency': 'SEK'},
    });
    final page = await open(tester, server, RidePaymentMethod(label: 'Cash'));
    await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
    await tester.pumpAndSettle();
    final seen = texts();
    debugPrint('ROW 2 page: $seen');
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await page.done;
    expect(server.patches, hasLength(1), reason: 'set-up: it was sent');
    final start = L10n.current.cardHoldShown('|').split('|').first.trim();
    expect(seen.where((t) => t.contains(start)), isNotEmpty);
  });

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
    Navigator.of(
      tester.element(find.byKey(const ValueKey('payment-switch-error'))),
    ).pop();
    await tester.pumpAndSettle();
    await page.done;
    expect(locked, 1);
  });
}
