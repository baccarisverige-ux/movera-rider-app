import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payment_screen_fakes.dart';
import 'add_card_fakes.dart';

/// Payment screens D-3: "+ Add payment method" on both hosts. Shown only
/// where a card can be added now (rule h: card off → no route to Add Method /
/// Cc / Add card / Aa from either host); after an add the host lists the new
/// card, and on the ride sheet a tap selects it on the ride.
RiderAppConfig _config({List<String>? methods, String? card}) =>
    RiderAppConfig.fromJson({
      'version': 7,
      'zoneId': RiderZones.home.id,
      'currency': 'SEK',
      'country': 'SE',
      'paymentMethods': methods ?? ['cash', 'card', 'apple_pay'],
      'paymentOptions': [
        {'method': 'cash', 'status': 'available'},
        if (card != null) {'method': 'card', 'status': card},
      ],
    })!;

RideSelectionController _ride(
  SavedCardsController cards, {
  List<String> zone = const ['cash', 'card', 'apple_pay'],
  Map<String, String>? options = const {
    'cash': 'available',
    'card': 'available',
    'apple_pay': 'available',
  },
}) {
  final ride = RideSelectionController(
    flags: const FeatureFlags(),
    savedCards: cards,
  );
  ride.setZonePaymentMethods(zone);
  ride.setPaymentOptions(options);
  return ride;
}

PaymentScreenController _sheet(
  RideSelectionController ride,
  SavedCardsController cards, {
  required bool cardsOnServer,
}) => PaymentScreenController(
  defaults: ProfilePaymentDefaultController(
    repository: FakeDefaults(),
    legacy: MemoryDefaultPaymentStore('cash'),
    offer: (m) async => MethodOffer.available,
    cards: () async => cards.list(),
    platform: () => TargetPlatform.iOS,
    clock: () => paymentNow,
  ),
  cards: cards,
  offer: (m) async => MethodOffer.available,
  shownBalance: () async => null,
  loadBusiness: () async => false,
  saveBusiness: (_) async {},
  platform: () => TargetPlatform.iOS,
  clock: () => paymentNow,
  ride: () => rideMethodsOf(ride, cardsOnServer: cardsOnServer),
);

const _add = ValueKey('payment-add-method');

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Wallet & Payments rule (cardAddableIn)', () {
    for (final (name, config, server, web, shown) in [
      (
        'card available, server cards',
        _config(card: 'available'),
        true,
        false,
        true,
      ),
      (
        'card OFF (production today: not in the zone)',
        _config(methods: ['cash', 'apple_pay']),
        true,
        false,
        false,
      ),
      ('card listed, no option (off)', _config(), true, false, false),
      ('card coming soon', _config(card: 'coming_soon'), true, false, false),
      (
        'demo / test build (no server cards)',
        _config(card: 'available'),
        false,
        false,
        false,
      ),
      ('the web', _config(card: 'available'), true, true, false),
    ]) {
      test('$name → ${shown ? 'shown' : 'hidden'}', () {
        expect(cardAddableIn(config, cardsOnServer: server, web: web), shown);
      });
    }
  });

  group('ride sheet rule (rideMethodsOf.cardAddable)', () {
    final cards = SavedCardsController(store: MemorySavedCardsStore());
    for (final (name, zone, options, server, shown) in [
      (
        'trip zone takes card now',
        const ['cash', 'card'],
        const {'cash': 'available', 'card': 'available'},
        true,
        true,
      ),
      (
        'card OFF in the trip zone',
        const ['cash'],
        const {'cash': 'available'},
        true,
        false,
      ),
      (
        'card coming soon',
        const ['cash', 'card'],
        const {'cash': 'available', 'card': 'coming_soon'},
        true,
        false,
      ),
      (
        'older server (no paymentOptions)',
        const ['cash', 'card'],
        null,
        true,
        false,
      ),
      (
        'demo / test build',
        const ['cash', 'card'],
        const {'cash': 'available', 'card': 'available'},
        false,
        false,
      ),
    ]) {
      test('$name → ${shown ? 'shown' : 'hidden'}', () {
        final ride = _ride(cards, zone: zone, options: options);
        addTearDown(ride.dispose);
        expect(rideMethodsOf(ride, cardsOnServer: server).cardAddable, shown);
      });
    }
  });

  testWidgets(
    'rule h, Wallet & Payments as the app wires it: no "+ Add payment method"',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(WalletPaymentsTab), findsOneWidget);
      expect(find.byKey(_add), findsNothing);
      expect(await appCardAddable(), isFalse);
    },
  );

  testWidgets(
    'rule h, ride sheet with card OFF in the trip zone: no "+ Add payment method"',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final cards = SavedCardsController(store: MemorySavedCardsStore());
        final ride = _ride(
          cards,
          zone: const ['cash'],
          options: const {'cash': 'available'},
        );
        addTearDown(ride.dispose);
        var opened = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: PaymentScreenPage(
              controller: _sheet(ride, cards, cardsOnServer: true),
              onAddPaymentMethod: () async {
                opened++;
                return false;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_add), findsNothing);
        expect(opened, 0);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'ride sheet: after an add the new card is listed, a tap selects it on the ride',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(402, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      try {
        final store = MemorySavedCardsStore(const [visa]);
        final cards = SavedCardsController(store: store);
        final ride = _ride(cards);
        addTearDown(ride.dispose);
        await tester.runAsync(ride.loadSavedCards);
        ride.selectPaymentByBrand('cash');
        String? answer = 'unset';
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answer = await PaymentScreenPage.open(
                  context,
                  controller: _sheet(ride, cards, cardsOnServer: true),
                  // As select_ride_pickers.dart: the add flow, then the
                  // ride's own loadSavedCards.
                  onAddPaymentMethod: () async {
                    final before = ride.selectedPaymentItem()?.brand;
                    store.cards = [...store.cards, newCard];
                    await cards.load();
                    await ride.loadSavedCards();
                    keepRideMethod(ride, before);
                    return true;
                  },
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('payment-row-card:$testPm')),
          findsNothing,
        );
        await tester.tap(find.byKey(_add));
        await tester.pumpAndSettle();
        final row = find.byKey(const ValueKey('payment-row-card:$testPm'));
        expect(row, findsOneWidget);
        expect(
          ride.selectedPaymentItem()?.brand,
          'cash',
          reason: 'adding a card never changes the ride\'s method by itself',
        );
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
        await tester.pumpAndSettle();
        expect(answer, 'card:$testPm');
        final index = ride.payments().indexWhere((p) => p.brand == answer);
        ride.selectPayment(index);
        expect(ride.selectedPaymentItem()?.brand, 'card:$testPm');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  group('Fable FIX 3: removing a card from the ride sheet', () {
    const cardB = SavedCard(
      id: 'pm_b',
      brand: 'mastercard',
      last4: '5454',
      expMonth: 4,
      expYear: 2031,
      holder: '',
    );

    Future<(RideSelectionController, String?)> removeVia(
      WidgetTester tester, {
      required String rideOn,
      required String removeId,
    }) async {
      final store = MemorySavedCardsStore(const [visa, cardB]);
      final cards = SavedCardsController(store: store);
      final ride = _ride(cards);
      addTearDown(ride.dispose);
      await tester.runAsync(ride.loadSavedCards);
      ride.selectPaymentByBrand(rideOn);
      expect(ride.selectedPaymentItem()?.brand, rideOn);
      final sheet = _sheet(ride, cards, cardsOnServer: true);
      tester.view.physicalSize = const Size(402, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? answer = 'unset';
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answer = await PaymentScreenPage.open(
                context,
                controller: sheet,
                // As select_ride_pickers.dart: the Add flow (here: Aa →
                // Remove on the shared list), then the ride reads its
                // cards and keeps its method (keepRideMethod).
                onAddPaymentMethod: () async {
                  final before = ride.selectedPaymentItem()?.brand;
                  await cards.remove(removeId);
                  await ride.loadSavedCards();
                  keepRideMethod(ride, before);
                  return true;
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_add));
      await tester.pumpAndSettle();
      final now = ride.selectedPaymentItem()?.brand;
      // The sheet shows the ride's method checked.
      expect(
        find.descendant(
          of: find.byKey(ValueKey('payment-row-$now')),
          matching: find.byKey(const ValueKey('payment-row-selected')),
        ),
        findsOneWidget,
        reason: 'the sheet checks the ride\'s method $now',
      );
      await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
      await tester.pumpAndSettle();
      return (ride, answer);
    }

    testWidgets(
      'the ride is on card A, A is removed → a method the ride lists (Pay in car), checked; never another card',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          final (ride, answer) = await removeVia(
            tester,
            rideOn: 'card:pm_visa',
            removeId: 'pm_visa',
          );
          final now = ride.selectedPaymentItem()?.brand;
          expect(now, 'cash');
          expect(ride.payments().map((p) => p.brand), contains(now));
          expect(answer, isNull, reason: 'no tap: nothing more to change');
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'the ride is on card B, A (not the ride\'s) is removed → still B',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          final (ride, answer) = await removeVia(
            tester,
            rideOn: 'card:pm_b',
            removeId: 'pm_visa',
          );
          expect(ride.selectedPaymentItem()?.brand, 'card:pm_b');
          expect(answer, isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    test(
      'keepRideMethod without the sheet: removed → Pay in car; kept → same',
      () async {
        final store = MemorySavedCardsStore(const [visa, cardB]);
        final cards = SavedCardsController(store: store);
        final ride = _ride(cards);
        addTearDown(ride.dispose);
        await ride.loadSavedCards();
        ride.selectPaymentByBrand('card:pm_visa');
        await cards.remove('pm_visa');
        await ride.loadSavedCards();
        keepRideMethod(ride, 'card:pm_visa');
        expect(ride.selectedPaymentItem()?.brand, 'cash');
        ride.selectPaymentByBrand('card:pm_b');
        keepRideMethod(ride, 'card:pm_b');
        expect(ride.selectedPaymentItem()?.brand, 'card:pm_b');
      },
    );
  });

  testWidgets('Wallet & Payments: after an add the list is read again', (
    tester,
  ) async {
    final h = Harness(cards: const [visa]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletPaymentsTab(
            controller: h.controller,
            onAddPaymentMethod: () async {
              h.store.cards = [...h.store.cards, newCard];
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Visa •••• 1881'), findsNothing);
    await tester.tap(find.byKey(_add));
    await tester.pumpAndSettle();
    expect(find.text('Visa •••• 1881'), findsOneWidget);
  });
}
