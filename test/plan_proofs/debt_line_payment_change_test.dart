import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';

/// A rider who owes for an earlier ride changes how a ride is paid. The
/// server charges the debt together with a ride paid by card, Apple Pay or
/// Google Pay (cardDebtPay.ts nextRideTakesDebts), so the rider reads it
/// before Confirm.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  const owed = Money(18000, 'SEK');
  final line = find.byKey(const ValueKey('payment-switch-card-debt'));

  Future<List<String>> open(
    WidgetTester tester, {
    String current = 'cash',
    TargetPlatform platform = TargetPlatform.iOS,
    Future<Money?> Function(String currency)? debt,
  }) async {
    final asked = <String>[];
    final methods = RideMethods(
      selectable: [
        'cash',
        platform == TargetPlatform.iOS ? 'apple' : 'google_pay',
        'card:pm_visa',
      ],
      current: current,
    );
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
    final method = RidePaymentMethod(label: 'Cash')..value = current;
    // Not awaited: it ends when the page closes.
    // ignore: unawaited_futures
    changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(25000, 'SEK'),
      reread: () async => true,
      loadMethods: (_) async => methods,
      cardDebt: (currency) {
        asked.add(currency);
        return debt == null ? Future.value(owed) : debt(currency);
      },
      controller: (methods) => PaymentScreenController(
        defaults: ProfilePaymentDefaultController(
          repository: FakeDefaults(),
          legacy: MemoryDefaultPaymentStore('cash'),
          offer: (m) async => MethodOffer.available,
          cards: () async => const [visa],
          platform: () => platform,
          clock: () => paymentNow,
        ),
        cards: SavedCardsController(store: MemorySavedCardsStore(const [visa])),
        offer: (m) async => MethodOffer.available,
        shownBalance: () async => null,
        loadBusiness: () async => false,
        saveBusiness: (_) async {},
        platform: () => platform,
        clock: () => paymentNow,
        ride: () => methods,
      ),
    );
    await tester.pumpAndSettle();
    return asked;
  }

  Future<void> pick(WidgetTester tester, String brand) async {
    await tester.tap(find.byKey(ValueKey('payment-row-$brand')));
    await tester.pumpAndSettle();
  }

  for (final (brand, platform) in [
    ('card:pm_visa', TargetPlatform.iOS),
    ('card:pm_visa', TargetPlatform.android),
  ]) {
    testWidgets('to $brand, ${platform.name}: the debt is there before '
        'Confirm', (tester) async {
      final asked = await open(tester, platform: platform);
      expect(line, findsNothing, reason: 'nothing chosen yet');
      await pick(tester, brand);
      expect(asked, ['SEK'], reason: "the ride's currency");
      expect(
        find.descendant(
          of: line,
          matching: find.text(
            L10n.current.cardDebtQuoteLine(formatMoney(owed)),
          ),
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(line).dy,
        lessThanOrEqualTo(
          tester
              .getTopLeft(find.byKey(const ValueKey('payment-switch-confirm')))
              .dy,
        ),
      );
    });
  }

  // The server takes no older debt with such a ride (contract
  // cardPayments.walletNeverAutomatic): the line would be untrue.
  for (final (brand, platform) in [
    ('apple', TargetPlatform.iOS),
    ('google_pay', TargetPlatform.android),
  ]) {
    testWidgets('to $brand: no line', (tester) async {
      await open(tester, platform: platform);
      await pick(tester, 'card:pm_visa');
      expect(line, findsOneWidget, reason: 'control: a card takes it');
      await pick(tester, brand);
      expect(line, findsNothing);
      expect(find.byKey(const ValueKey('payment-switch-confirm')), findsOne);
    });
  }

  testWidgets('back to the method the ride has: no line', (tester) async {
    await open(tester);
    await pick(tester, 'card:pm_visa');
    await pick(tester, 'cash');
    expect(line, findsNothing);
  });

  testWidgets('nothing owed: no line', (tester) async {
    await open(tester, debt: (_) async => null);
    await pick(tester, 'card:pm_visa');
    expect(line, findsNothing);
  });

  testWidgets('only a disputed debt (total 0): no line', (tester) async {
    await open(tester, debt: (_) async => const Money(0, 'SEK'));
    await pick(tester, 'card:pm_visa');
    expect(line, findsNothing);
  });

  testWidgets('the wallet cannot be read: the change still works', (
    tester,
  ) async {
    await open(tester, debt: (_) async => throw StateError('no answer'));
    await pick(tester, 'card:pm_visa');
    expect(line, findsNothing);
    expect(find.byKey(const ValueKey('payment-switch-confirm')), findsOne);
  });
}
