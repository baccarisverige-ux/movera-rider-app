// WALLET-HOOK-R (Rules plan/WALLET-STEPS-S2.md: owner 2026-12-09 "pay row
// tap on Choose a ride opens Wallet & Payments as a HALF SHEET"; b3 pay
// line): behind the pay-in-car wallet flag
// (FeatureFlags.enableWalletPayInCarOnly), tapping the Choose a ride pay
// row opens the Wallet & Payments half sheet, and the pay row's sub-line
// reads "Wallet −X" while the Movera balance is used on this ride. Flag
// OFF = today (the pay sheet, today's sub-line).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/presentation/pay_with_page.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ride_choice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

import '../choose_ride_v38_harness.dart';

const _on = FeatureFlags(enableWalletPayInCarOnly: true);
final _off = FeatureFlags();

const _paySubline = ValueKey('select-ride-pay-subline');
const _payWallet = ValueKey('select-ride-pay-wallet');
const _halfSheet = ValueKey('wallet-half-sheet');

Future<RideSelectionController> _open(
  WidgetTester tester, {
  required FeatureFlags flags,
  double balance = 0,
}) async {
  final selection = await pumpV38(tester, flags: flags, ids: ['economy']);
  selection.walletCurrency = selection.currency;
  selection.setWalletBalance(balance);
  tester.element(find.byType(SelectRide)).markNeedsBuild();
  await v38Frames(tester, 5);
  return selection;
}

/// Closes the screen and lets the sheets' and pages' timers run out.
Future<void> _close(WidgetTester tester) async {
  await v38Close(tester);
  await tester.pump(const Duration(minutes: 5));
}

String _fareText(RideSelectionController s) => formatMoney(
  Money(s.moneyOf(s.priceFor('economy', 259)).amountMinor, s.currency),
);

void main() {
  setUp(() => walletRideChoice.resetForNewRide());
  tearDown(() => walletRideChoice.resetForNewRide());

  group('flag OFF = today', () {
    testWidgets('no wallet line, tap does not open the wallet sheet', (
      tester,
    ) async {
      await _open(tester, flags: _off, balance: 45);
      expect(find.byKey(_payWallet), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(_paySubline)).data,
        L10n.current.payInCarSubline,
      );
      await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
      await v38Frames(tester, 10);
      expect(find.byKey(_halfSheet), findsNothing);
      // Today's pay page opened instead; close it.
      expect(find.byType(PayWithPage), findsOneWidget);
      Navigator.of(tester.element(find.byType(PayWithPage))).pop();
      await v38Frames(tester, 20);
      await _close(tester);
    });
  });

  group('flag ON', () {
    testWidgets('pay_row_tap_opens_wallet_half_sheet', (tester) async {
      await _open(tester, flags: _on, balance: 45);
      await tester.tap(find.byKey(const ValueKey('select-ride-payment')));
      await v38Frames(tester, 10);
      expect(find.byKey(_halfSheet), findsOneWidget);
      await _close(tester);
    });

    testWidgets('pay_line_wallet_part: "Wallet −45 kr" while the balance '
        'is used', (tester) async {
      final selection = await _open(tester, flags: _on, balance: 45);
      final wallet = formatMoney(Money(4500, selection.currency));
      expect(find.byKey(_payWallet), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(_payWallet)).data,
        L10n.current.payInCarWalletUsed(wallet),
      );
      expect(L10n.current.payInCarWalletUsed(wallet), contains('Wallet'));
      expect(L10n.current.payInCarWalletUsed(wallet), contains(wallet));
      await _close(tester);
    });

    testWidgets('a balance above the fare uses the fare only', (tester) async {
      final selection = await _open(tester, flags: _on, balance: 5000);
      expect(
        tester.widget<Text>(find.byKey(_payWallet)).data,
        L10n.current.payInCarWalletUsed(_fareText(selection)),
      );
      await _close(tester);
    });

    testWidgets('switch OFF for this ride: today\'s sub-line again', (
      tester,
    ) async {
      await _open(tester, flags: _on, balance: 45);
      expect(find.byKey(_payWallet), findsOneWidget);
      walletRideChoice.set(false, balanceMinor: 4500);
      await v38Frames(tester, 3);
      expect(find.byKey(_payWallet), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(_paySubline)).data,
        L10n.current.payInCarSubline,
      );
      await _close(tester);
    });

    testWidgets('no balance or a debt: no wallet line', (tester) async {
      await _open(tester, flags: _on);
      expect(find.byKey(_payWallet), findsNothing);
      await _close(tester);
      await _open(tester, flags: _on, balance: -20);
      expect(find.byKey(_payWallet), findsNothing);
      await _close(tester);
    });
  });
}
