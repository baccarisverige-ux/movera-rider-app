import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';

/// What the agreement step of one wallet booking ended with.
sealed class WalletAgreementOutcome {
  const WalletAgreementOutcome();
}

/// The rider agreed to [version] (now, or earlier: the server said so).
/// Every POST of this booking flow carries `walletAgreement {version,
/// accepted: true}`.
class WalletAgreementAgreed extends WalletAgreementOutcome {
  const WalletAgreementAgreed(this.version);
  final int version;
}

/// The rider closed the sheet: nothing is sent, no text, the method stays.
class WalletAgreementDismissed extends WalletAgreementOutcome {
  const WalletAgreementDismissed();
}

/// The agreement could not be read ([error]: the ApiError or the format
/// error): nothing is booked.
class WalletAgreementUnread extends WalletAgreementOutcome {
  const WalletAgreementUnread(this.error);
  final Object error;
}

/// Shows the agreement sheet with the server's text; true = "Agree and
/// continue", false = dismissed.
typedef WalletAgreementAsk = Future<bool> Function(WalletAgreement agreement);

/// Payment screens D-4b (contract.json#cardPayments.walletAgreement): the
/// agreement step of ONE booking flow. It reads GET /rider/wallet-agreement
/// each time a flow's wallet step opens, asks only when this rider has not
/// agreed to the current version, and keeps the answer in memory for this
/// flow only (a repeat of the same booking does not ask again). A new flow
/// makes a new step; nothing is kept across app starts.
class WalletAgreementStep {
  WalletAgreementStep({
    required WalletAgreementRepository repository,
    required WalletAgreementAsk ask,
  }) : _repository = repository,
       _ask = ask;

  final WalletAgreementRepository _repository;
  final WalletAgreementAsk _ask;

  String? _method;
  int? _agreed;

  /// The agreement for [method] (`apple_pay` / `google_pay`) in [zoneId].
  /// [again]: the server refused the version sent (400
  /// wallet_agreement_required / 409 wallet_agreement_outdated): read again
  /// and ask with the new text.
  Future<WalletAgreementOutcome> run({
    required String method,
    required String zoneId,
    bool again = false,
  }) async {
    if (!again && _method == method && _agreed != null) {
      return WalletAgreementAgreed(_agreed!);
    }
    _method = null;
    _agreed = null;
    final WalletAgreement agreement;
    try {
      agreement = await _repository.read(method: method, zoneId: zoneId);
    } catch (error) {
      return WalletAgreementUnread(error);
    }
    if (!agreement.accepted && !await _ask(agreement)) {
      return const WalletAgreementDismissed();
    }
    _method = method;
    _agreed = agreement.version;
    return WalletAgreementAgreed(agreement.version);
  }
}
