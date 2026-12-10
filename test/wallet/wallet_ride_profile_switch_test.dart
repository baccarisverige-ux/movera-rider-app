import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemWallet extends WalletStore {
  @override
  Future<double> loadBalance() async => 0;

  @override
  Future<void> saveBalance(double value) async {}
}

/// Owner 2026-12-08 (decisions/session-2026-12-08-answers.md:87, mockup
/// plan/mockups/wallet-payments-personal-business.png): the RIDE PROFILE
/// switch (Personal | Business) on Wallet & Payments > Payments, saved on
/// the account, ONE value shared with the Choose a ride badge.
void main() {
  const payInCar = FeatureFlags(enableWalletPayInCarOnly: true);

  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    DemoFeatures.debugOverride = false;
  });
  tearDown(() => DemoFeatures.debugOverride = null);

  Future<WalletController> pump(
    WidgetTester tester,
    RideProfileChoice profile, {
    FeatureFlags flags = payInCar,
  }) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final wallet = WalletController(store: _MemWallet());
    await tester.pumpWidget(
      MaterialApp(
        home: WalletScreen(flags: flags, wallet: wallet, rideProfile: profile),
      ),
    );
    await tester.pumpAndSettle();
    return wallet;
  }

  testWidgets('setting ON: RIDE PROFILE with Personal selected and the '
      'shared note', (tester) async {
    await pump(tester, RideProfileChoice());
    expect(find.text(L10n.current.rideProfileUpper), findsOneWidget);
    expect(find.text(L10n.current.profilePersonal), findsOneWidget);
    expect(find.text(L10n.current.profileBusiness), findsOneWidget);
    expect(find.text(L10n.current.rideProfileSharedNote), findsOneWidget);
    // Personal is selected: white text on the black pill.
    expect(
      tester.widget<Text>(find.text(L10n.current.profilePersonal)).style!.color,
      Colors.white,
    );
  });

  testWidgets('Business tapped: the shared value and the account change', (
    tester,
  ) async {
    final profile = RideProfileChoice();
    final wallet = await pump(tester, profile);
    await tester.tap(find.text(L10n.current.profileBusiness));
    await tester.pumpAndSettle();
    expect(profile.business, isTrue);
    expect((await wallet.loadPayments()).business, isTrue);
  });

  testWidgets('changed elsewhere (Choose a ride): the screen follows', (
    tester,
  ) async {
    final profile = RideProfileChoice();
    await pump(tester, profile);
    profile.set(true);
    await tester.pumpAndSettle();
    final businessText = tester.widget<Text>(
      find.text(L10n.current.profileBusiness),
    );
    expect(businessText.style!.color, Colors.white);
  });

  testWidgets('setting OFF: no ride profile (today)', (tester) async {
    await pump(tester, RideProfileChoice(), flags: FeatureFlags.current);
    expect(find.text(L10n.current.rideProfileUpper), findsNothing);
  });
}
