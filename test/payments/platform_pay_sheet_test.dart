import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';

void main() {
  group('FakePlatformPaySheet', () {
    test('records label + amount = price and returns the pm', () async {
      final sheet = FakePlatformPaySheet(
        result: const PlatformPaySucceeded('pm_wallet_1'),
      );
      final r = await sheet.paymentMethodFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'SEK',
      );
      expect(r, isA<PlatformPaySucceeded>());
      expect((r as PlatformPaySucceeded).paymentMethodId, 'pm_wallet_1');
      expect(sheet.calls, hasLength(1));
      expect(sheet.calls.single.amount.amountMinor, 17900);
      expect(sheet.calls.single.label, 'Movera');
      expect(sheet.calls.single.currency, 'SEK');
    });

    test('cancel and failure results pass through', () async {
      final c = FakePlatformPaySheet(result: const PlatformPayCancelled());
      expect(
        await c.paymentMethodFor(
          amount: const Money(100),
          label: 'Movera',
          currency: 'SEK',
        ),
        isA<PlatformPayCancelled>(),
      );
      final f = FakePlatformPaySheet(
        result: const PlatformPayFailed(message: 'x'),
      );
      expect(
        await f.paymentMethodFor(
          amount: const Money(100),
          label: 'Movera',
          currency: 'SEK',
        ),
        isA<PlatformPayFailed>(),
      );
    });

    test('web fake is not available and never opens', () async {
      final web = FakePlatformPaySheet.web();
      expect(await web.available(), isFalse);
      final r = await web.paymentMethodFor(
        amount: const Money(100),
        label: 'Movera',
        currency: 'SEK',
      );
      expect(r, isA<PlatformPayUnavailable>());
    });
  });

  group('request params (Q1: only "Pay Movera {amount}")', () {
    test('Apple Pay: one cart item, label + price in major units', () {
      final p = applePayParamsFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'sek',
        merchantCountryCode: 'SE',
      );
      expect(p.currencyCode, 'SEK');
      expect(p.merchantCountryCode, 'SE');
      expect(p.cartItems, hasLength(1));
      final item = p.cartItems.single as ImmediateCartSummaryItem;
      expect(item.label, 'Movera');
      expect(item.amount, '179.00');
    });

    test('Apple Pay amount uses the currency exponent (TND 3)', () {
      final p = applePayParamsFor(
        amount: const Money(1500, 'TND'),
        label: 'Movera',
        currency: 'TND',
        merchantCountryCode: 'TN',
      );
      expect((p.cartItems.single as ImmediateCartSummaryItem).amount, '1.500');
    });

    test('Google Pay: amount in minor units, merchant name = label', () {
      final p = googlePayParamsFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'SEK',
        merchantCountryCode: 'SE',
        testEnv: true,
      );
      expect(p.$1.merchantName, 'Movera');
      expect(p.$1.currencyCode, 'SEK');
      expect(p.$1.testEnv, isTrue);
      expect(p.$2.amount, 17900);
    });
  });

  group('StripePlatformPaySheet', () {
    test('maps pm id, cancel, failure; label + price reach Stripe', () async {
      PlatformPayPaymentMethodParams? seen;
      var mode = 'ok';
      final sheet = StripePlatformPaySheet(
        merchantCountryCode: 'SE',
        isApple: () => true,
        supported: () async => true,
        create: (params) async {
          seen = params;
          if (mode == 'cancel') {
            throw const StripeException(
              error: LocalizedErrorMessage(code: FailureCode.Canceled),
            );
          }
          if (mode == 'fail') {
            throw const StripeException(
              error: LocalizedErrorMessage(
                code: FailureCode.Failed,
                message: 'no',
              ),
            );
          }
          return 'pm_apple_1';
        },
      );
      expect(await sheet.available(), isTrue);
      final ok = await sheet.paymentMethodFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'SEK',
      );
      expect((ok as PlatformPaySucceeded).paymentMethodId, 'pm_apple_1');
      final apple = seen!.mapOrNull(applePay: (a) => a.applePayParams)!;
      final item = apple.cartItems.single as ImmediateCartSummaryItem;
      expect(item.label, 'Movera');
      expect(item.amount, '179.00');

      mode = 'cancel';
      expect(
        await sheet.paymentMethodFor(
          amount: const Money(17900),
          label: 'Movera',
          currency: 'SEK',
        ),
        isA<PlatformPayCancelled>(),
      );
      mode = 'fail';
      final f = await sheet.paymentMethodFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'SEK',
      );
      expect((f as PlatformPayFailed).message, 'no');
    });

    test('not supported = unavailable, sheet never opens', () async {
      var opened = false;
      final sheet = StripePlatformPaySheet(
        merchantCountryCode: 'SE',
        isApple: () => false,
        supported: () async => false,
        create: (_) async {
          opened = true;
          return 'pm_x';
        },
      );
      expect(await sheet.available(), isFalse);
      expect(
        await sheet.paymentMethodFor(
          amount: const Money(100),
          label: 'Movera',
          currency: 'SEK',
        ),
        isA<PlatformPayUnavailable>(),
      );
      expect(opened, isFalse);
    });

    test('Google path sends googlePay params with minor amount', () async {
      PlatformPayPaymentMethodParams? seen;
      final sheet = StripePlatformPaySheet(
        merchantCountryCode: 'SE',
        isApple: () => false,
        supported: () async => true,
        create: (p) async {
          seen = p;
          return 'pm_g';
        },
      );
      await sheet.paymentMethodFor(
        amount: const Money(17900),
        label: 'Movera',
        currency: 'SEK',
      );
      final amt = seen!.mapOrNull(
        googlePay: (g) => g.googlePayPaymentMethodParams.amount,
      );
      expect(amt, 17900);
    });
  });

  group('W2 walletSheetAnswerOf / openWalletSheet', () {
    test('maps each result to plain values', () {
      expect(walletSheetAnswerOf(const PlatformPaySucceeded('pm_1')), (
        paymentMethodId: 'pm_1',
        cancelled: false,
      ));
      expect(walletSheetAnswerOf(const PlatformPayCancelled()), (
        paymentMethodId: null,
        cancelled: true,
      ));
      expect(walletSheetAnswerOf(const PlatformPayUnavailable()), (
        paymentMethodId: null,
        cancelled: false,
      ));
      expect(walletSheetAnswerOf(const PlatformPayFailed()), (
        paymentMethodId: null,
        cancelled: false,
      ));
    });

    test(
      'opens the sheet with the label and the price in its currency',
      () async {
        final sheet = FakePlatformPaySheet(
          result: const PlatformPaySucceeded('pm_w2'),
        );
        final a = await openWalletSheet(
          amount: const Money(25900, 'SEK'),
          label: 'Movera ride (estimate)',
          sheet: sheet,
        );
        expect(a.paymentMethodId, 'pm_w2');
        expect(sheet.calls.single.amount.amountMinor, 25900);
        expect(sheet.calls.single.currency, 'SEK');
        expect(sheet.calls.single.label, 'Movera ride (estimate)');
      },
    );
  });

  test('Google Pay test mode follows the build (not production = test)', () {
    expect(
      StripePlatformPaySheet().googleTestEnv,
      !AppEnv.current.isProduction,
    );
    expect(StripePlatformPaySheet(googleTestEnv: false).googleTestEnv, isFalse);
  });
}
