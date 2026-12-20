import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/contracts/money.dart';

/// What the Apple Pay / Google Pay sheet gave back. No texts here: each
/// caller (booking D2, method switch S2) maps it to its own words.
sealed class PlatformPayResult {
  const PlatformPayResult();
}

/// The rider approved: [paymentMethodId] (pm_...) goes to the server as the
/// ride's / switch's paymentMethodId.
class PlatformPaySucceeded extends PlatformPayResult {
  const PlatformPaySucceeded(this.paymentMethodId);
  final String paymentMethodId;
}

/// The rider closed the sheet: no booking, no switch.
class PlatformPayCancelled extends PlatformPayResult {
  const PlatformPayCancelled();
}

/// Apple Pay / Google Pay is not available here (web, no wallet, no Stripe).
class PlatformPayUnavailable extends PlatformPayResult {
  const PlatformPayUnavailable();
}

/// The sheet failed; [message] when Stripe gives one.
class PlatformPayFailed extends PlatformPayResult {
  const PlatformPayFailed({this.message, this.error});
  final String? message;
  final Object? error;
}

/// The shared wallet sheet (W1). iPhone = Apple Pay, Android = Google Pay.
/// Owner Q1 (2026-12-19): the sheet shows only "Pay {label} {amount}":
/// [label] is the contract `walletSheet.label`, [amount] the ride price
/// (never the hold).
abstract interface class PlatformPaySheet {
  Future<bool> available();

  Future<PlatformPayResult> paymentMethodFor({
    required Money amount,
    required String label,
    required String currency,
  });
}

/// Money as a major-unit string for Apple Pay ("179.00", TND "1.500").
String _major(Money amount, String currency) {
  final exp = Money.exponentOf(currency);
  final per = Money.minorPerMajor(currency);
  final neg = amount.amountMinor < 0;
  final abs = amount.amountMinor.abs();
  final whole = abs ~/ per;
  if (exp == 0) return '${neg ? '-' : ''}$whole';
  final frac = (abs % per).toString().padLeft(exp, '0');
  return '${neg ? '-' : ''}$whole.$frac';
}

/// Apple Pay request: ONE cart item = [label] + price (Q1).
ApplePayParams applePayParamsFor({
  required Money amount,
  required String label,
  required String currency,
  required String merchantCountryCode,
}) {
  final code = currency.toUpperCase();
  return ApplePayParams(
    merchantCountryCode: merchantCountryCode,
    currencyCode: code,
    cartItems: [
      ApplePayCartSummaryItem.immediate(
        label: label,
        amount: _major(amount, code),
      ),
    ],
  );
}

/// Google Pay request: merchant name = [label], amount in minor units.
(GooglePayParams, GooglePayPaymentMethodParams) googlePayParamsFor({
  required Money amount,
  required String label,
  required String currency,
  required String merchantCountryCode,
  bool testEnv = false,
}) => (
  GooglePayParams(
    testEnv: testEnv,
    merchantCountryCode: merchantCountryCode,
    currencyCode: currency.toUpperCase(),
    merchantName: label,
  ),
  GooglePayPaymentMethodParams(amount: amount.amountMinor),
);

/// Opens the native sheet and returns the pm id. Tests pass a fake.
typedef PlatformPayCreate =
    Future<String> Function(PlatformPayPaymentMethodParams params);

Future<String> _stripeCreate(PlatformPayPaymentMethodParams params) async {
  final r = await Stripe.instance.createPlatformPayPaymentMethod(
    params: params,
  );
  return r.paymentMethod.id;
}

Future<bool> _stripeSupported() => Stripe.instance.isPlatformPaySupported();

bool _defaultIsApple() =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// [googleTestEnv]: Google Pay's test mode; by default on for every build
/// that is not production (AppEnv.current), off for production.
/// The real sheet via `flutter_stripe` platform pay. On web use
/// [FakePlatformPaySheet.web] (not available).
class StripePlatformPaySheet implements PlatformPaySheet {
  StripePlatformPaySheet({
    this.merchantCountryCode = 'SE',
    bool? googleTestEnv,
    bool Function()? isApple,
    Future<bool> Function()? supported,
    PlatformPayCreate? create,
  }) : googleTestEnv = googleTestEnv ?? !AppEnv.current.isProduction,
       _isApple = isApple ?? _defaultIsApple,
       _supported = supported ?? _stripeSupported,
       _create = create ?? _stripeCreate;

  final String merchantCountryCode;
  final bool googleTestEnv;
  final bool Function() _isApple;
  final Future<bool> Function() _supported;
  final PlatformPayCreate _create;

  @override
  Future<bool> available() async {
    try {
      return await _supported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<PlatformPayResult> paymentMethodFor({
    required Money amount,
    required String label,
    required String currency,
  }) async {
    if (!await available()) return const PlatformPayUnavailable();
    final PlatformPayPaymentMethodParams params;
    if (_isApple()) {
      params = PlatformPayPaymentMethodParams.applePay(
        applePayParams: applePayParamsFor(
          amount: amount,
          label: label,
          currency: currency,
          merchantCountryCode: merchantCountryCode,
        ),
      );
    } else {
      final g = googlePayParamsFor(
        amount: amount,
        label: label,
        currency: currency,
        merchantCountryCode: merchantCountryCode,
        testEnv: googleTestEnv,
      );
      params = PlatformPayPaymentMethodParams.googlePay(
        googlePayParams: g.$1,
        googlePayPaymentMethodParams: g.$2,
      );
    }
    try {
      final id = await _create(params);
      if (id.isEmpty) return const PlatformPayFailed();
      return PlatformPaySucceeded(id);
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) {
        return const PlatformPayCancelled();
      }
      return PlatformPayFailed(message: e.error.message, error: e);
    } catch (e) {
      return PlatformPayFailed(error: e);
    }
  }
}

/// One recorded sheet request (fake only).
class PlatformPayCall {
  const PlatformPayCall({
    required this.amount,
    required this.label,
    required this.currency,
  });
  final Money amount;
  final String label;
  final String currency;
}

/// Fake for tests and web. Records each request in [calls].
class FakePlatformPaySheet implements PlatformPaySheet {
  FakePlatformPaySheet({
    this.result = const PlatformPaySucceeded('pm_fake_wallet'),
    this.isAvailable = true,
  });

  /// Web: Apple Pay / Google Pay not available; the sheet never opens.
  FakePlatformPaySheet.web()
    : result = const PlatformPayUnavailable(),
      isAvailable = false;

  PlatformPayResult result;
  bool isAvailable;
  final List<PlatformPayCall> calls = [];

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<PlatformPayResult> paymentMethodFor({
    required Money amount,
    required String label,
    required String currency,
  }) async {
    if (!isAvailable) return const PlatformPayUnavailable();
    calls.add(
      PlatformPayCall(amount: amount, label: label, currency: currency),
    );
    return result;
  }
}

/// W2: what a booking needs from the sheet, in plain values, so a caller
/// that imports this file `deferred as` never names its types:
/// [paymentMethodId] set = approved; [cancelled] = the rider closed it;
/// neither = failed or not available (the declined sheet).
typedef WalletSheetAnswer = ({String? paymentMethodId, bool cancelled});

/// W2: [result] as a [WalletSheetAnswer].
WalletSheetAnswer walletSheetAnswerOf(PlatformPayResult result) =>
    switch (result) {
      PlatformPaySucceeded(:final paymentMethodId) => (
        paymentMethodId: paymentMethodId,
        cancelled: false,
      ),
      PlatformPayCancelled() => (paymentMethodId: null, cancelled: true),
      PlatformPayUnavailable() ||
      PlatformPayFailed() => (paymentMethodId: null, cancelled: false),
    };

/// W2: opens the phone's sheet ([StripePlatformPaySheet], or [sheet]) for
/// [amount] (the ride price, never the hold) labelled [label] (contract
/// walletSheet.label).
Future<WalletSheetAnswer> openWalletSheet({
  required Money amount,
  required String label,
  PlatformPaySheet? sheet,
}) async => walletSheetAnswerOf(
  await (sheet ?? StripePlatformPaySheet()).paymentMethodFor(
    amount: amount,
    label: label,
    currency: amount.currency,
  ),
);
