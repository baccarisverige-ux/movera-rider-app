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

/// L-CONFIRM-LINES-TWO: the debt line (#878) and the card hold line
/// (contract 0.18.247, switchCardHold) both sit above Confirm on the
/// Payment page of a booked ride. A rider who owes for an earlier ride and
/// moves this one to a card reads both, the debt first, then the hold,
/// then Confirm; on a small phone with large text too.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  const owed = Money(18000, 'SEK');
  const held = Money(32000, 'SEK');
  final debtLine = find.byKey(const ValueKey('payment-switch-card-debt'));
  final holdLine = find.byKey(const ValueKey('card-hold-shown'));
  final confirm = find.byKey(const ValueKey('payment-switch-confirm'));

  Future<void> open(WidgetTester tester) async {
    final methods = RideMethods(
      selectable: const ['cash', 'apple', 'card:pm_visa'],
      current: 'cash',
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
    // The server named the hold of a move to a card (the last read).
    final method = RidePaymentMethod(label: 'Cash')
      ..value = 'cash'
      ..switchCardHold = held;
    // Not awaited: it ends when the page closes.
    // ignore: unawaited_futures
    changeRidePayment(
      ctx,
      tripId: 'trp_1',
      method: method,
      price: const Money(25000, 'SEK'),
      reread: () async => true,
      loadMethods: (_) async => methods,
      cardDebt: (_) async => owed,
      controller: (methods) => PaymentScreenController(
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
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String brand) async {
    final row = find.byKey(ValueKey('payment-row-$brand'));
    // At large text the row can be below the fold: scrolled to, as the
    // rider does.
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  void expectBothAboveConfirm(WidgetTester tester) {
    expect(
      find.descendant(
        of: debtLine,
        matching: find.text(L10n.current.cardDebtQuoteLine(formatMoney(owed))),
      ),
      findsOneWidget,
    );
    expect(holdLine, findsOneWidget);
    expect(
      tester.widget<Text>(holdLine).data,
      L10n.current.cardHoldShown(formatMoney(held)),
    );
    // The debt, then the hold, then Confirm; nothing on top of another.
    expect(
      tester.getBottomLeft(debtLine).dy,
      lessThanOrEqualTo(tester.getTopLeft(holdLine).dy),
    );
    expect(
      tester.getBottomLeft(holdLine).dy,
      lessThanOrEqualTo(tester.getTopLeft(confirm).dy),
    );
  }

  testWidgets('to card:pm_visa with a debt and a hold: both lines, the debt '
      'first, then the hold, then Confirm', (tester) async {
    await open(tester);
    expect(debtLine, findsNothing, reason: 'nothing chosen yet');
    expect(holdLine, findsNothing, reason: 'nothing chosen yet');
    await pick(tester, 'card:pm_visa');
    expectBothAboveConfirm(tester);
  });

  testWidgets('to apple with a debt and a hold: only the hold, then Confirm '
      '(an Apple Pay ride takes no older debt)', (tester) async {
    await open(tester);
    await pick(tester, 'apple');
    expect(debtLine, findsNothing);
    expect(
      tester.widget<Text>(holdLine).data,
      L10n.current.cardHoldShown(formatMoney(held)),
    );
    expect(
      tester.getBottomLeft(holdLine).dy,
      lessThanOrEqualTo(tester.getTopLeft(confirm).dy),
    );
  });

  testWidgets('back to cash: neither line', (tester) async {
    await open(tester);
    await pick(tester, 'card:pm_visa');
    await pick(tester, 'cash');
    expect(debtLine, findsNothing);
    expect(holdLine, findsNothing);
  });

  testWidgets('320x568 at text size 2: both lines and Confirm fit, '
      'nothing cut', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await pick(tester, 'card:pm_visa');
    expect(tester.takeException(), isNull);
    expectBothAboveConfirm(tester);
    expect(tester.getBottomLeft(confirm).dy, lessThanOrEqualTo(568));
  });
}
