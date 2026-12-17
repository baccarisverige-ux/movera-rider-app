import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Payment screens D-2 (Fable 2026-12-17): the REAL hosts mount the one body
/// with the app's own wiring (no injected controller). The category pay row
/// opening the "Payment" screen is proven in
/// test/ride_selection/audit_fix_wallet_balance_test.dart (Choose a ride →
/// PaymentScreenPage).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void expectAppTab(WidgetTester tester) {
    final tab = tester.widget<WalletPaymentsTab>(
      find.byType(WalletPaymentsTab),
    );
    expect(tab.controller, isNull, reason: 'the app wiring, not a test one');
    expect(tab.onWalletFirstChanged, isNull, reason: 'no switch as it ships');
    // D-3: wired; shown only where card is on (here: not readable → none).
    expect(tab.onAddPaymentMethod, isNotNull);
    // D-V (owner 2026-12-17): wired; the row shows only where vouchers
    // are on (here: no server config → none, checked below).
    expect(tab.onAddVoucher, isNotNull);
    expect(find.byType(PaymentMethodsBody), findsOneWidget);
    expect(find.text('Payment methods'), findsOneWidget);
    expect(find.text('Pay in car'), findsOneWidget);
    expect(find.byKey(const ValueKey('movera-balance-switch')), findsNothing);
    expect(find.byKey(const ValueKey('payment-add-method')), findsNothing);
    expect(find.byKey(const ValueKey('movera-add-voucher')), findsNothing);
  }

  testWidgets('WalletScreen (the Payments tab host) mounts the app\'s tab', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pumpAndSettle();
    expectAppTab(tester);
  });

  testWidgets(
    'Wallet & Payments → Payments: the same tab (Home tab bar entry)',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: WalletAndPaymentsScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Payments'));
      await tester.pumpAndSettle();
      expectAppTab(tester);
    },
  );
}
