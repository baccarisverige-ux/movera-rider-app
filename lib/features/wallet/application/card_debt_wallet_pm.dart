import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';

/// Wave 2 D-8: W1's [PlatformPaySheet] as Pay now's wallet pm source. Loaded
/// with `deferred as` (Fable size rule), so Stripe's platform pay code stays
/// out of main.dart.js.
CardDebtWalletPmSource walletPmFrom(PlatformPaySheet sheet) =>
    ({required Money amount, required String label}) async {
      final result = await sheet.paymentMethodFor(
        amount: amount,
        label: label,
        currency: amount.currency,
      );
      return switch (result) {
        PlatformPaySucceeded(:final paymentMethodId) => CardDebtWalletPmGot(
          paymentMethodId,
        ),
        PlatformPayCancelled() => const CardDebtWalletPmClosed(),
        PlatformPayUnavailable() ||
        PlatformPayFailed() => const CardDebtWalletPmNone(),
      };
    };

/// The app's source: the Stripe sheet on a phone, "not available" on web.
Future<CardDebtWalletPm> appWalletPm({
  required Money amount,
  required String label,
}) => walletPmFrom(
  kIsWeb ? FakePlatformPaySheet.web() : StripePlatformPaySheet(),
)(amount: amount, label: label);
