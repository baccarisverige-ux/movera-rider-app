/// Wave 2 (d) Pay now in the web demo (contract 0.18.229 debtWallet.payNow):
/// POST /rider/card-debts/{tripId}/pay with a paymentMethodId (a saved card or
/// a fresh Apple Pay / Google Pay pm) answers the debt as paid. Without one:
/// 400 validation, as the server does. Any other path: null (not ours).
(int, Map<String, dynamic>)? demoCardDebtPayAnswer(
  String path,
  String method,
  Map<String, dynamic> body,
) {
  const prefix = '/api/v1/rider/card-debts/';
  if (method != 'POST' || !path.startsWith(prefix) || !path.endsWith('/pay')) {
    return null;
  }
  final tripId = Uri.decodeComponent(
    path.substring(prefix.length, path.length - '/pay'.length),
  );
  final pm = body['paymentMethodId'];
  if (tripId.isEmpty || tripId.contains('/') || pm is! String || pm.isEmpty) {
    return (
      400,
      {
        'code': 'validation_error',
        'message': 'paymentMethodId is required.',
        'retryable': false,
      },
    );
  }
  return (
    200,
    {
      'tripId': tripId,
      'amount': {'amountMinor': 17900, 'currency': 'SEK'},
      'status': 'paid',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'nextRetryAt': null,
    },
  );
}
