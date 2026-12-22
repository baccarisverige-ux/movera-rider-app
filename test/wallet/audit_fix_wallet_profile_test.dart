import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Owner 2026-12-10 approved the switch (was FLOW-11 hidden): Personal |
  // Business shows by default, and it is one value shared with Choose a
  // ride (the 'movera_payment_business' pref, RideProfileChoice).
  testWidgets('FLOW-11: the Business toggle is shown and shares its value '
      'with Choose a ride', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Business'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(RideProfileChoice.key, 'movera_payment_business');
    expect(await tester.runAsync(RideProfileChoice.load), isFalse);
    await tester.tap(find.text('Business'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(RideProfileChoice.load), isTrue);
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(RideProfileChoice.load), isFalse);
  });

  testWidgets('FLOW-11: the toggle returns once Business is switched on', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WalletScreen(flags: FeatureFlags(enableBusinessProfile: true)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Business'), findsOneWidget);
  });

  testWidgets('FLOW-17: Payments shows the wallet after a top-up elsewhere', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: WalletAndPaymentsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Payments'));
    await tester.pumpAndSettle();
    // Payment screens D-2 (picture 1a): the wallet is the Movera credit row.
    expect(find.text('Movera credit: 0,00\u00A0kr'), findsOneWidget);
    expect(find.text('Movera credit: 150,00\u00A0kr'), findsNothing);

    // A top-up lands while the Payments tab is already built.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Wallet'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(WalletStore.balanceKey, 150);
    });
    await tester.tap(find.widgetWithText(OutlinedButton, 'Payments'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Movera credit: 150,00\u00A0kr'), findsOneWidget);
    expect(find.text('Movera credit: 0,00\u00A0kr'), findsNothing);
  });
}
