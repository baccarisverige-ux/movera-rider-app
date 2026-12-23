import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/cleaning_fee/data/fake_cleaning_fee_repository.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'payment_screen_fakes.dart';

/// Payment screens D-2: the Payments tab of Wallet & Payments beside the
/// owner's pictures 1a / 1b / 1i / 2i / 1l / 2l (and 9d, Receipts at the
/// bottom for Business). The tab widget is the real one; these goldens pass
/// the switch / add / voucher callbacks so the pictures can be compared. The
/// last golden is the whole Wallet & Payments screen AS IT SHIPS (demo data):
/// no Movera balance switch, no Add payment method, no voucher row.
class _NoWorkEmail implements BusinessReceiptEmailRepository {
  @override
  Future<WorkEmailState?> load() async => const WorkEmailState();
  @override
  Future<WorkEmailStart> start(String email) => throw UnimplementedError();
  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) =>
      throw UnimplementedError();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  const cash = {
    'cash': 'available',
    'apple_pay': 'available',
    'google_pay': 'available',
  };
  final shots = <(String, TargetPlatform, Harness Function())>[
    (
      '1a_personal_iphone',
      TargetPlatform.iOS,
      () => Harness(offer: cash, balance: const Money(0)),
    ),
    (
      '1b_personal_android',
      TargetPlatform.android,
      () => Harness(
        platform: TargetPlatform.android,
        offer: cash,
        balance: const Money(0),
      ),
    ),
    (
      '1i_business_iphone',
      TargetPlatform.iOS,
      () => Harness(offer: cash, business: true, balance: const Money(0)),
    ),
    (
      '2i_business_android',
      TargetPlatform.android,
      () => Harness(
        platform: TargetPlatform.android,
        offer: cash,
        business: true,
        balance: const Money(0),
      ),
    ),
    (
      '1l_visa_selected_iphone',
      TargetPlatform.iOS,
      () => Harness(
        cards: const [visa],
        defaults: const ProfilePaymentDefaults(
          personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
        ),
        balance: const Money(0),
      ),
    ),
    (
      '2l_visa_selected_android',
      TargetPlatform.android,
      () => Harness(
        platform: TargetPlatform.android,
        cards: const [visa],
        defaults: const ProfilePaymentDefaults(
          personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
        ),
        balance: const Money(0),
      ),
    ),
  ];
  for (final (name, platform, make) in shots) {
    // Owner answer 3 (2026-12-17): Wallet & Payments ships WITHOUT the
    // Movera balance switch (wp_screen_as_shipped_iphone.png below). These
    // shots pass a switch callback only to compare the layout with the
    // owner's pictures: picture comparison only, not shipped.
    testWidgets(
      'golden: W&P Payments tab $name (picture comparison only, not shipped)',
      (tester) async {
        tester.view.physicalSize = const Size(402, 874);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        debugDefaultTargetPlatformOverride = platform;
        final h = make();
        final receipts = BusinessReceiptEmailController(_NoWorkEmail())..load();
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Colors.white,
              body: WalletPaymentsTab(
                controller: h.controller,
                onWalletFirstChanged: (_) {},
                onAddPaymentMethod: () async => false,
                onAddVoucher: () async => false,
                receipts: ReceiptsSection(controller: receipts),
                // J23b: no cleaning claim (no server in a picture test).
                cleaningFees: FakeCleaningFeeRepository(const []),
              ),
            ),
          ),
        );
        await _settle(tester);
        await expectLater(
          find.byType(WalletPaymentsTab),
          matchesGoldenFile('goldens/wp_tab_$name.png'),
        );
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'golden: Wallet & Payments AS IT SHIPS (demo data): no switch, no Add payment method, no voucher row',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.pumpWidget(
        const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: WalletAndPaymentsScreen(initialTab: 1),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const ValueKey('movera-balance-switch')), findsNothing);
      expect(find.byKey(const ValueKey('payment-add-method')), findsNothing);
      expect(find.byKey(const ValueKey('movera-add-voucher')), findsNothing);
      expect(find.text('Payment methods'), findsOneWidget);
      await expectLater(
        find.byType(WalletAndPaymentsScreen),
        matchesGoldenFile('goldens/wp_screen_as_shipped_iphone.png'),
      );
      debugDefaultTargetPlatformOverride = null;
    },
  );

  test('flags: the tab keeps today\'s Business gate', () {
    expect(FeatureFlags.current.businessProfile, isTrue);
  });
}
