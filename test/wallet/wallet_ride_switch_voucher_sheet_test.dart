import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ride_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemWallet extends WalletStore {
  _MemWallet(this.balance);
  double balance;

  @override
  Future<double> loadBalance() async => balance;

  @override
  Future<void> saveBalance(double value) async => balance = value;
}

class _ServerVouchers implements VoucherRedeemer {
  bool already = false;

  @override
  Future<VoucherOutcome> redeem(
    String code, {
    required String currency,
  }) async => VoucherCredited(
    const Money(5000, 'SEK'),
    balance: const Money(9900, 'SEK'),
    alreadyRedeemed: already,
  );
}

/// Owner 2026-12-09 additions (plan/mockups/wallet-half-sheet-with-switch.png):
/// the per-ride "Use Movera balance" switch, the voucher code row (credited
/// to the wallet) and the Wallet & Payments half sheet. All behind the
/// pay-in-car wallet setting (OFF).
void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DemoFeatures.debugOverride = false;
  });
  tearDown(() => DemoFeatures.debugOverride = null);

  void tallView(WidgetTester tester, [Size size = const Size(390, 1600)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('cash due', () {
    test('switch_on_uses_balance', () {
      expect(
        WalletRideCash.of(
          fareMinor: 16500,
          balanceMinor: 1500,
          useBalance: true,
        ),
        const WalletRideCash(walletMinor: 1500, cashMinor: 15000),
      );
      // A balance above the fare covers it all, nothing in the car.
      expect(
        WalletRideCash.of(
          fareMinor: 9000,
          balanceMinor: 20000,
          useBalance: true,
        ),
        const WalletRideCash(walletMinor: 9000, cashMinor: 0),
      );
    });

    test('switch_off_pays_full_price', () {
      expect(
        WalletRideCash.of(
          fareMinor: 16500,
          balanceMinor: 1500,
          useBalance: false,
        ),
        const WalletRideCash(walletMinor: 0, cashMinor: 16500),
      );
    });

    test('negative_balance_switch_locked_on: the debt is added', () {
      final choice = WalletRideChoice();
      expect(choice.set(false, balanceMinor: -4500), isFalse);
      expect(choice.shownOn(-4500), isTrue);
      expect(
        WalletRideCash.of(
          fareMinor: 16500,
          balanceMinor: -4500,
          useBalance: false,
        ),
        const WalletRideCash(walletMinor: 0, cashMinor: 21000),
      );
    });

    test('the choice is per ride: a new ride starts ON', () {
      final choice = WalletRideChoice();
      choice.set(false, balanceMinor: 1000);
      expect(choice.useBalance, isFalse);
      choice.resetForNewRide();
      expect(choice.useBalance, isTrue);
    });
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    required double balance,
    WalletRideChoice? choice,
    VoucherRedeemer? vouchers,
    FeatureFlags flags = payInCar,
  }) async {
    tallView(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WalletHome(
            wallet: WalletController(store: _MemWallet(balance)),
            flags: flags,
            rideChoice: choice ?? WalletRideChoice(),
            vouchers: vouchers ?? FixtureVoucherRedeemer(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  CupertinoSwitch theSwitch(WidgetTester tester) => tester.widget(
    find.descendant(
      of: find.byKey(const ValueKey('wallet-use-balance')),
      matching: find.byType(CupertinoSwitch),
    ),
  );

  testWidgets('switch row: ON by default, black track, turns OFF', (
    tester,
  ) async {
    final choice = WalletRideChoice();
    await pumpHome(tester, balance: 15, choice: choice);

    expect(find.text(L10n.current.walletUseBalanceOnRide), findsOneWidget);
    expect(find.text(L10n.current.walletUseBalanceOnRideSub), findsOneWidget);
    final on = theSwitch(tester);
    expect(on.value, isTrue);
    expect(on.activeTrackColor, Colors.black);
    expect(on.onChanged, isNotNull);

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(choice.useBalance, isFalse);
    expect(theSwitch(tester).value, isFalse);
  });

  testWidgets('negative_balance_switch_locked_on: shown ON and disabled', (
    tester,
  ) async {
    final choice = WalletRideChoice();
    await pumpHome(tester, balance: -45, choice: choice);

    final locked = theSwitch(tester);
    expect(locked.value, isTrue);
    expect(locked.onChanged, isNull);
    expect(
      find.text(
        L10n.current.walletUseBalanceLockedSub(
          formatMoney(const Money(4500, 'SEK')),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('setting OFF: no switch, no voucher row (today)', (tester) async {
    await pumpHome(tester, balance: 15, flags: const FeatureFlags());
    expect(find.byKey(const ValueKey('wallet-use-balance')), findsNothing);
    expect(find.byKey(const ValueKey('wallet-voucher')), findsNothing);
  });

  group('voucher code', () {
    Future<void> enter(WidgetTester tester, String code) async {
      final field = find.descendant(
        of: find.byKey(const ValueKey('wallet-voucher')),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, code);
      await tester.tap(find.text(L10n.current.walletVoucherAdd));
      await tester.pumpAndSettle();
    }

    testWidgets('a valid code is added to the wallet balance, with a toast', (
      tester,
    ) async {
      await pumpHome(tester, balance: 15);
      await enter(tester, 'movera50');
      final added = formatMoney(const Money(5000, 'SEK'));
      expect(find.text(L10n.current.walletVoucherAdded(added)), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wallet-balance'))).data,
        formatMoney(const Money(6500, 'SEK')),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('server credit: the balance becomes the server\'s; '
        'alreadyRedeemed says "already added" and adds nothing', (
      tester,
    ) async {
      final server = _ServerVouchers();
      await pumpHome(tester, balance: 15, vouchers: server);
      await enter(tester, 'MOVERA50');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wallet-balance'))).data,
        formatMoney(const Money(9900, 'SEK')),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      server.already = true;
      await enter(tester, 'MOVERA50');
      final amount = formatMoney(const Money(5000, 'SEK'));
      expect(
        find.text(L10n.current.walletVoucherAlreadyAdded(amount)),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('wallet-balance'))).data,
        formatMoney(const Money(9900, 'SEK')),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('invalid, used and expired codes say why', (tester) async {
      await pumpHome(tester, balance: 0);
      await enter(tester, 'NOPE');
      expect(find.text(L10n.current.walletVoucherInvalid), findsOneWidget);
      await enter(tester, 'OLD2025');
      expect(find.text(L10n.current.walletVoucherExpired), findsOneWidget);
      await enter(tester, 'MOVERA50');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await enter(tester, 'MOVERA50');
      expect(find.text(L10n.current.walletVoucherUsed), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('half_sheet_shows_all_wallet_content_scrollable', (tester) async {
    tallView(tester, const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showWalletAndPaymentsSheet(
                  context,
                  flags: payInCar,
                  wallet: WalletController(store: _MemWallet(15)),
                  rideChoice: WalletRideChoice(),
                  vouchers: FixtureVoucherRedeemer(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('wallet-half-sheet'));
    expect(sheet, findsOneWidget);
    // Opens at about 70 % of the screen.
    final top = tester.getTopLeft(sheet).dy;
    expect(top, closeTo(844 * 0.3, 12));
    // The same content as the screen: tabs, card, switch, voucher, and the
    // last line of the Wallet tab, reached by scrolling inside.
    expect(find.text(L10n.current.walletAndPayments), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-balance')), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-use-balance')), findsOneWidget);
    final last = find.text(L10n.current.topUpsUnavailable);
    await tester.scrollUntilVisible(
      last,
      200,
      scrollable: find
          .descendant(of: sheet, matching: find.byType(Scrollable))
          .first,
    );
    expect(last.hitTestable(), findsOneWidget);

    // Dragged up it reaches the full height.
    await tester.pumpAndSettle();
    final handle = find.byKey(const ValueKey('wallet-half-sheet-handle'));
    await tester.drag(handle, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(sheet).dy, lessThan(30));

    // Dragged down it closes.
    await tester.drag(handle, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });
}
