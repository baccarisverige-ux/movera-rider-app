import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

// QA wallet_standalone re-pathed (owner picture (e): no Add funds on the
// Wallet tab; top-up hidden until later). The UI top-up coverage the robot
// used to give lives here, on the standalone WalletHome().

class _MemWallet extends WalletStore {
  _MemWallet(this.balance);
  double balance;
  int saves = 0;

  @override
  Future<double> loadBalance() async => balance;

  @override
  Future<void> saveBalance(double value) async {
    saves++;
    balance = value;
  }
}

Finder _amount(int value) => find.byWidgetPredicate((widget) {
  if (widget is! Text) return false;
  final text = (widget.data ?? '').replaceAll('\u00a0', ' ');
  return RegExp('^(kr\\s?$value(,00)?|$value(,00)?\\s?kr)\$').hasMatch(text);
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<_MemWallet> pumpHome(WidgetTester tester) async {
    final store = _MemWallet(50);
    await tester.pumpWidget(
      MaterialApp(
        home: WalletHome(wallet: WalletController(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add funds (demo)'));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('picking an amount alone does not change the balance', (
    tester,
  ) async {
    final store = await pumpHome(tester);
    expect(_amount(500), findsOneWidget);
    await tester.tap(_amount(500));
    await tester.pumpAndSettle();
    expect(store.balance, 50);
    expect(store.saves, 0);
    expect(find.text('Simulate top-up'), findsOneWidget);
  });

  testWidgets('pick 500 then dismiss the sheet: the balance is unchanged', (
    tester,
  ) async {
    final store = await pumpHome(tester);
    await tester.tap(_amount(500));
    await tester.pumpAndSettle();
    // Dismiss by tapping the barrier above the sheet.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('Simulate top-up'), findsNothing);
    expect(store.balance, 50);
    expect(store.saves, 0);
  });
}
