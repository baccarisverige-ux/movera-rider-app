import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemWallet extends WalletStore {
  double balance = 50;

  @override
  Future<double> loadBalance() async => balance;

  @override
  Future<void> saveBalance(double value) async => balance = value;
}

/// Wallet step a2 (plan/WALLET-STEPS-S2.md, Rule D): with the pay-in-car
/// wallet setting ON the existing Wallet & Payments screen shows the
/// balance only: no top-up, no cards, no Apple Pay, no wallet as a
/// payment method. Nothing is removed: the setting OFF is today's screen.
void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => DemoFeatures.debugOverride = null);

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  test('the setting is OFF in a bare FeatureFlags; the TestFlight app '
      'flags turn it ON (WALLET-R-TF)', () {
    expect(const FeatureFlags().walletPayInCarOnly, isFalse);
    expect(FeatureFlags.current.walletPayInCarOnly, isTrue);
    expect(FeatureFlags.release.walletPayInCarOnly, isTrue);
  });

  testWidgets('wallet tab: setting ON, even in the demo, offers no top-up', (
    tester,
  ) async {
    tallView(tester);
    DemoFeatures.debugOverride = true; // the demo would offer a top-up
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletHome(
            wallet: WalletController(store: _MemWallet()),
            flags: payInCar,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add funds (demo)'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add funds unavailable'),
    );
    expect(button.onPressed, isNull);
    // The balance stays.
    expect(find.byKey(const ValueKey('wallet-balance')), findsOneWidget);
  });

  testWidgets('wallet tab: setting OFF keeps the demo top-up (today)', (
    tester,
  ) async {
    tallView(tester);
    DemoFeatures.debugOverride = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletHome(wallet: WalletController(store: _MemWallet())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add funds (demo)'), findsOneWidget);
  });

  testWidgets('"Add funds unavailable" is lighter and readable when ON', (
    tester,
  ) async {
    tallView(tester);
    DemoFeatures.debugOverride = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletHome(
            wallet: WalletController(store: _MemWallet()),
            flags: payInCar,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add funds unavailable'),
    );
    const disabled = {WidgetState.disabled};
    final background = button.style!.backgroundColor!.resolve(disabled)!;
    final foreground = button.style!.foregroundColor!.resolve(disabled)!;
    // A light pill on the dark card, with dark (not faded) text.
    expect(background.computeLuminance(), greaterThan(0.6));
    expect(foreground.computeLuminance(), lessThan(0.25));
    expect(foreground.a, greaterThan(0.9));
  });

  testWidgets('payments tab: setting ON lists pay in car only', (tester) async {
    tallView(tester);
    DemoFeatures.debugOverride = true;
    final wallet = WalletController(store: _MemWallet());
    await tester.pumpWidget(
      MaterialApp(
        home: WalletScreen(flags: payInCar, wallet: wallet),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pay in car'), findsOneWidget);
    expect(find.text('Apple Pay'), findsNothing);
    expect(find.text('Add card'), findsNothing);
    expect(find.text('Swish'), findsNothing);
    expect(find.text('Card'), findsNothing);
    // The wallet is a balance used automatically, not a payment method.
    expect(find.text('Movera Wallet'), findsNothing);
  });

  testWidgets('payments tab: setting OFF is unchanged (Add card shown)', (
    tester,
  ) async {
    tallView(tester);
    DemoFeatures.debugOverride = true;
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Add card'), findsOneWidget);
  });

  testWidgets('balance_per_currency: setting ON keeps one balance per '
      'currency, never a sum', (tester) async {
    tallView(tester);
    DemoFeatures.debugOverride = false;
    final wallet = WalletController(
      balances: ApiWalletRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient((request) async {
            final wanted = request.url.queryParameters['currency'] ?? 'SEK';
            const balances = [
              {'amountMinor': 6500, 'currency': 'EUR'},
              {'amountMinor': 3000, 'currency': 'SEK'},
            ];
            return http.Response(
              jsonEncode({
                'ownerId': 'rdr_1',
                'balance': balances.firstWhere((b) => b['currency'] == wanted),
                'balances': balances,
                'updatedAt': '2026-11-04T10:00:00Z',
              }),
              200,
            );
          }),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletHome(wallet: wallet, flags: payInCar),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final line = tester
        .widget<Text>(find.byKey(const ValueKey('wallet-balances-by-currency')))
        .data!;
    expect(
      line,
      '${formatMoney(const Money(6500, 'EUR'))} · '
      '${formatMoney(const Money(3000, 'SEK'))}',
    );
    expect(find.text(formatMoney(const Money(9500, 'SEK'))), findsNothing);
  });
}
