// A decision from a shown, translated name (as L-CARD-BY-NAME): a saved
// ride without its method id is told as a wallet ride from its name. The
// wallet is "Movera Wallet" in English, "Movera Plånbok" in Swedish and
// "Portefeuille Movera" in French; only the English one was known, so a
// Swedish or French wallet ride counted as card (the wallet balance check
// while searching, the wallet part of a cheaper route, the local charge).
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';

void main() {
  for (final name in [
    'wallet',
    'Movera Wallet',
    'Movera Plånbok',
    'Portefeuille Movera',
  ]) {
    test('"$name" is the wallet', () {
      expect(WalletController.isWalletPayment(name), isTrue);
    });
  }
  for (final name in ['Visa •••• 4242', 'Betala i bilen', 'Apple Pay', '']) {
    test('"$name" is not the wallet', () {
      expect(WalletController.isWalletPayment(name), isFalse);
    });
  }
}
