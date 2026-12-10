import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemWallet extends WalletStore {
  @override
  Future<double> loadBalance() async => 0;

  @override
  Future<void> saveBalance(double value) async {}
}

/// Owner 2026-12-09 (mockup plan/mockups/wallet-backseat-graphite.png):
/// with the pay-in-car wallet setting ON, the Wallet tab shows the back
/// seat picture, the white card (owner 2026-12-10 option B) and the lighter "Add funds unavailable";
/// the Payments tab shows the pay-in-car picture and pay in car only.
void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);
  const shot = ValueKey('wallet-golden');

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DemoFeatures.debugOverride = false;
  });
  tearDown(() => DemoFeatures.debugOverride = null);

  Future<void> precacheShown(WidgetTester tester) async {
    final images = [
      for (final e in find.byType(Image).evaluate())
        ((e.widget as Image).image, e),
    ];
    await tester.runAsync(() async {
      for (final (image, context) in images) {
        await precacheImage(image, context);
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> pump(WidgetTester tester, Widget body) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: shot,
          child: Scaffold(backgroundColor: Colors.white, body: body),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await precacheShown(tester);
  }

  testWidgets('wallet tab, pay-in-car setting ON', (tester) async {
    await pump(
      tester,
      WalletHome(
        wallet: WalletController(store: _MemWallet()),
        flags: payInCar,
      ),
    );
    final image = tester.widget<Image>(find.byType(Image).first);
    expect((image.image as ResizeImage).imageProvider, isA<AssetImage>());
    expect(
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      walletBackseatAsset,
    );
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/wallet_pay_in_car_wallet_tab.png'),
    );
  });

  testWidgets('owner 2026-12-10 option B: the balance card is white', (
    tester,
  ) async {
    await pump(
      tester,
      WalletHome(
        wallet: WalletController(store: _MemWallet()),
        flags: payInCar,
      ),
    );
    final card = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.byKey(const ValueKey('wallet-balance')),
            matching: find.byType(Container),
          ),
        )
        .firstWhere(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration! as BoxDecoration).borderRadius ==
                  BorderRadius.circular(28),
        );
    final box = card.decoration! as BoxDecoration;
    expect(box.color, Colors.white);
    expect(box.gradient, isNull);
    expect(box.border, Border.all(color: const Color(0xFFE5E5E5)));
    final balance = tester.widget<Text>(
      find.byKey(const ValueKey('wallet-balance')),
    );
    expect(balance.style!.color, walletCardInk);
    // The selected currency pill is black with white text.
    final sek = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('wallet-currency-SEK')),
        matching: find.byType(Text),
      ),
    );
    expect(sek.style!.color, Colors.white);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Add funds unavailable'),
    );
    const disabled = {WidgetState.disabled};
    expect(
      button.style!.backgroundColor!.resolve(disabled),
      walletCardButtonGrey,
    );
    expect(button.style!.foregroundColor!.resolve(disabled), walletCardInk);
  });

  testWidgets('payments tab, pay-in-car setting ON', (tester) async {
    await pump(
      tester,
      WalletScreen(
        embedded: true,
        flags: payInCar,
        wallet: WalletController(store: _MemWallet()),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      walletPayInCarAsset,
    );
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/wallet_pay_in_car_payments_tab.png'),
    );
  });

  testWidgets('setting OFF keeps the old picture and the blue card', (
    tester,
  ) async {
    await pump(
      tester,
      WalletHome(wallet: WalletController(store: _MemWallet())),
    );
    final image = tester.widget<Image>(find.byType(Image).first);
    expect(
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      'assets/images/wallet_rider_3d.webp',
    );
    expect(find.image(const AssetImage(walletBackseatAsset)), findsNothing);
  });
}
