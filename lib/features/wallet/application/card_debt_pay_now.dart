import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/application/card_debt_method_choice.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// What one Pay now tap ended with.
sealed class CardDebtPayOutcome {
  const CardDebtPayOutcome();
}

class CardDebtPayPaid extends CardDebtPayOutcome {
  const CardDebtPayPaid(this.debt);

  /// The server's CardDebt (status paid), when it could be read.
  final CardDebt? debt;
}

/// Why the server (or the bank) refused, in the contract's terms.
enum CardDebtPayRefusal {
  declined,
  cardStopped,
  disputed,
  notOpen,
  notFound,
  tooManyTries,
  busy,
  unknown,
}

/// The rider closed the Apple Pay / Google Pay sheet (nothing was sent), or
/// stopped the bank check (no second call, nothing charged).
class CardDebtPayCancelled extends CardDebtPayOutcome {
  const CardDebtPayCancelled();
}

class CardDebtPayRefused extends CardDebtPayOutcome {
  const CardDebtPayRefused(this.why);
  final CardDebtPayRefusal why;
}

/// P3 (contract v0.18.228 debtWallet.payNow): POST /rider/card-debts/{tripId}/pay
/// { paymentMethodId, paymentIntentId? } pays the whole debt on-session. One
/// Idempotency-Key per tap; a network error is sent once more with the SAME
/// key (never charged twice). 402 payment_action_required: the bank check with
/// [CardActionConfirmer], then the call again with paymentIntentId.
class CardDebtPayer {
  CardDebtPayer({
    required ApiClient api,
    required CardActionConfirmer confirmer,
  }) : _api = api,
       _confirmer = confirmer;

  /// The app's payer: [api] and the Stripe bank check.
  factory CardDebtPayer.forApi(ApiClient api) => CardDebtPayer(
    api: api,
    confirmer: StripeCardActionConfirmer(api: api),
  );

  final ApiClient _api;
  final CardActionConfirmer _confirmer;

  static String pathOf(String tripId) =>
      '/api/v1/rider/card-debts/${Uri.encodeComponent(tripId)}/pay';

  Future<CardDebtPayOutcome> pay(
    CardDebt debt, {
    required String paymentMethodId,
  }) async {
    final first = await _send(debt.tripId, {
      'paymentMethodId': paymentMethodId,
    });
    if (first is! _NeedsBank) return first.outcome;
    switch (await _confirmer.confirm(first.paymentIntentId)) {
      case CardActionSucceeded():
        final second = await _send(debt.tripId, {
          'paymentMethodId': paymentMethodId,
          'paymentIntentId': first.paymentIntentId,
        });
        // A second bank check is not started again: the rider taps once more.
        return second is _NeedsBank
            ? const CardDebtPayRefused(CardDebtPayRefusal.declined)
            : second.outcome;
      case CardActionCancelledByRider():
        // Fable F2 fix 5: the rider stopped the bank check. Not a decline:
        // no declined sheet, no second call (the server cleans up the pi_).
        return const CardDebtPayCancelled();
      case CardActionFailed() || CardActionCouldNotStart():
        // The server cleans up the unfinished intent.
        return const CardDebtPayRefused(CardDebtPayRefusal.declined);
    }
  }

  Future<_Answer> _send(String tripId, Map<String, dynamic> body) async {
    final key = newIdempotencyKey('card_debt');
    for (var attempt = 0; ; attempt++) {
      try {
        final json = await _api.post(
          pathOf(tripId),
          body: body,
          idempotencyKey: key,
        );
        return _Answer(CardDebtPayPaid(CardDebt.fromWire(json)));
      } on ApiError catch (error) {
        if (_isNetwork(error) && attempt == 0) continue;
        final intent = _intentOf(error);
        if (error.reason == 'payment_action_required' && intent != null) {
          return _NeedsBank(intent);
        }
        return _Answer(CardDebtPayRefused(_refusalOf(error)));
      } catch (_) {
        if (attempt == 0) continue;
        return const _Answer(CardDebtPayRefused(CardDebtPayRefusal.unknown));
      }
    }
  }

  static bool _isNetwork(ApiError e) =>
      e.code == 'NETWORK' || e.code == 'TIMEOUT';

  static String? _intentOf(ApiError e) {
    for (final line in e.details ?? const <String>[]) {
      if (line.startsWith('paymentIntentId:')) {
        final id = line.substring('paymentIntentId:'.length).trim();
        if (id.isNotEmpty) return id;
      }
    }
    return null;
  }

  static CardDebtPayRefusal _refusalOf(ApiError e) => switch (e.reason) {
    'payment_declined' ||
    'payment_action_required' => CardDebtPayRefusal.declined,
    'card_debt_card_stopped' => CardDebtPayRefusal.cardStopped,
    'card_debt_disputed' => CardDebtPayRefusal.disputed,
    'card_debt_not_open' => CardDebtPayRefusal.notOpen,
    'card_debt_not_found' => CardDebtPayRefusal.notFound,
    'card_debt_too_many_tries' => CardDebtPayRefusal.tooManyTries,
    'card_job_running' => CardDebtPayRefusal.busy,
    _ when e.statusCode == 404 => CardDebtPayRefusal.notFound,
    _ when e.statusCode == 429 => CardDebtPayRefusal.tooManyTries,
    _ => CardDebtPayRefusal.unknown,
  };
}

/// What the Apple Pay / Google Pay sheet gave Pay now (mapped from W1's
/// PlatformPayResult in card_debt_wallet_pm.dart, which loads deferred).
sealed class CardDebtWalletPm {
  const CardDebtWalletPm();
}

class CardDebtWalletPmGot extends CardDebtWalletPm {
  const CardDebtWalletPmGot(this.paymentMethodId);
  final String paymentMethodId;
}

/// The rider closed the sheet.
class CardDebtWalletPmClosed extends CardDebtWalletPm {
  const CardDebtWalletPmClosed();
}

/// Not available here, or the sheet failed.
class CardDebtWalletPmNone extends CardDebtWalletPm {
  const CardDebtWalletPmNone();
}

typedef CardDebtWalletPmSource =
    Future<CardDebtWalletPm> Function({
      required Money amount,
      required String label,
    });

/// One Pay now tap with [method] (wave 2): a saved card goes straight to
/// [CardDebtPayer.pay]; Apple Pay / Google Pay first asks [walletPm] (W1's
/// sheet) for a fresh pm (owner Q1=A: the sheet shows only "Pay Movera
/// {amount}"), then the same POST. Closing the sheet sends nothing.
Future<CardDebtPayOutcome> payCardDebtWith(
  CardDebtPayer payer,
  CardDebt debt,
  CardDebtMethod method, {
  CardDebtWalletPmSource? walletPm,
}) async {
  switch (method) {
    case CardDebtSavedCard(:final paymentMethodId):
      return payer.pay(debt, paymentMethodId: paymentMethodId);
    case CardDebtNoMethod():
      return const CardDebtPayCancelled();
    case CardDebtWallet():
      if (walletPm == null) {
        return const CardDebtPayRefused(CardDebtPayRefusal.unknown);
      }
      final pm = await walletPm(
        amount: debt.amount,
        label: cardDebtWalletSheetLabel,
      );
      return switch (pm) {
        CardDebtWalletPmGot(:final paymentMethodId) => payer.pay(
          debt,
          paymentMethodId: paymentMethodId,
        ),
        CardDebtWalletPmClosed() => const CardDebtPayCancelled(),
        CardDebtWalletPmNone() => const CardDebtPayRefused(
          CardDebtPayRefusal.unknown,
        ),
      };
  }
}

/// Owner Q1=A (2026-12-19): the debt's Apple / Google sheet says only
/// "Pay Movera {amount}" (the merchant name; no contract text).
const String cardDebtWalletSheetLabel = 'Movera';

class _Answer {
  const _Answer(this.outcome);
  final CardDebtPayOutcome outcome;
}

class _NeedsBank extends _Answer {
  const _NeedsBank(this.paymentIntentId)
    : super(const CardDebtPayRefused(CardDebtPayRefusal.declined));
  final String paymentIntentId;
}

/// The refusal in the contract's words (debtWallet.errorTexts); a declined
/// card and a busy server use the app's existing texts.
String cardDebtRefusalText(CardDebtPayRefusal why, AppLocalizations l10n) =>
    switch (why) {
      CardDebtPayRefusal.declined => l10n.topUpDeclined,
      CardDebtPayRefusal.cardStopped => l10n.cardDebtCardStopped,
      CardDebtPayRefusal.disputed => l10n.cardDebtDisputed,
      CardDebtPayRefusal.notOpen => l10n.cardDebtNotOpen,
      CardDebtPayRefusal.notFound => l10n.cardDebtNotFound,
      CardDebtPayRefusal.tooManyTries => l10n.cardDebtTooManyTries,
      CardDebtPayRefusal.busy || CardDebtPayRefusal.unknown => l10n.errServer,
    };

/// debtWallet.texts.paid for [debt]: "{amount} for your ride on {date} is paid…".
String cardDebtPaidText(CardDebt debt, AppLocalizations l10n) =>
    l10n.cardDebtPaid(formatMoney(debt.amount), cardDebtDate(debt));

/// The stop reasons of a card that cannot be used (contract `debtWallet`
/// hardStopDeclineCodes and hardStopAdviceCodes).
const cardDebtStoppedCodes = {
  'lost_card',
  'stolen_card',
  'pickup_card',
  'restricted_card',
  'fraudulent',
  'merchant_blacklist',
  'security_violation',
  'stop_payment_order',
  'revocation_of_authorization',
  'revocation_of_all_authorizations',
  'invalid_account',
  'new_account_information_available',
  'expired_card',
  'incorrect_number',
  'invalid_number',
  'card_not_supported',
  'currency_not_supported',
  'transaction_not_allowed',
  'not_permitted',
  'service_not_allowed',
  'invalid_expiry_month',
  'invalid_expiry_year',
  'pin_try_exceeded',
  'do_not_try_again',
  'confirm_card_data',
};

/// The reason line of a payable [debt] (contract 0.18.245
/// `debtWallet.stateTexts`, the first row that fits). Null: no row fits,
/// only the amount and Pay now, never a promise to try again.
String? cardDebtReasonText(CardDebt debt, AppLocalizations l10n) {
  if (debt.triedDaily) return l10n.cardDebtTryTomorrow;
  final amount = formatMoney(debt.amount);
  final date = cardDebtDate(debt);
  return switch (debt.stopReason) {
    'authentication_required' ||
    'authentication_not_handled' => l10n.cardDebtTryNeedsYou(amount, date),
    'max_tries' => l10n.cardDebtMaxTries,
    final code when cardDebtStoppedCodes.contains(code) =>
      switch (debt.paymentMethodLast4) {
        final last4? => l10n.cardDebtTryStopped(amount, date, last4),
        // Apple Pay / Google Pay, or a removed card: no number to name.
        null => l10n.cardDebtCardStopped,
      },
    _ => null,
  };
}

/// The ride's date in the app's language ("Ride on {date}").
String cardDebtDate(CardDebt debt) =>
    L10n.formatDate(debt.createdAt.toLocal(), 'yMMMd');

/// Wave 2 D-8 (E, Wallet tab): the phone wallet Pay now may use:
/// `apple_pay` on iPhone / `google_pay` on Android, only when [zoneMethods]
/// lists it, the zone's publishable key comes with GET
/// /rider/wallet-agreement and the phone has it set up (W's
/// [platformPayAvailableWithKey], used as is). Web or any miss: null.
Future<String?> cardDebtWalletMethod({
  required String zoneId,
  required List<String> zoneMethods,
  required ApiClient api,
}) async {
  if (kIsWeb) return null;
  final method = switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'apple_pay',
    TargetPlatform.android => 'google_pay',
    _ => null,
  };
  if (method == null || !zoneMethods.contains(method)) return null;
  final agreement = await ApiWalletAgreementRepository(
    api: api,
  ).read(method: method, zoneId: zoneId);
  return await platformPayAvailableWithKey(agreement.publishableKey)
      ? method
      : null;
}
