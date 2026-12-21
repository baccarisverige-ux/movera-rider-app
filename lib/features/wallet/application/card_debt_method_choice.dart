/// Wave 2 (d) Pay now: which method one Pay now tap uses. The wallet on the
/// phone first (Apple Pay on iPhone, Google Pay on Android), then the saved
/// card, else none (the row shows debtWallet.texts.payNowNoCard, no button).
sealed class CardDebtMethod {
  const CardDebtMethod();
}

/// Apple Pay / Google Pay: the pm comes from the platform sheet at the tap.
class CardDebtWallet extends CardDebtMethod {
  const CardDebtWallet(this.method);

  /// `apple_pay` | `google_pay`.
  final String method;
}

class CardDebtSavedCard extends CardDebtMethod {
  const CardDebtSavedCard(this.paymentMethodId);
  final String paymentMethodId;
}

class CardDebtNoMethod extends CardDebtMethod {
  const CardDebtNoMethod();
}

CardDebtMethod cardDebtMethodChoice({
  required String? walletMethod,
  required String? savedCardId,
}) {
  if (walletMethod == 'apple_pay' || walletMethod == 'google_pay') {
    return CardDebtWallet(walletMethod!);
  }
  if (savedCardId != null && savedCardId.isNotEmpty) {
    return CardDebtSavedCard(savedCardId);
  }
  return const CardDebtNoMethod();
}
