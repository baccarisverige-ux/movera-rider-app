/// Contract v0.18.229 `appPaymentMethods.methods` (P2 K5a): the ids of
/// Klarna, Revolut Pay and Link. Kept in core so the zone config can read
/// them apart from ZoneDefaults.paymentMethods; everything else about them
/// is in features/payments/domain/app_payment_methods.dart.
const List<String> kAppMethods = ['klarna', 'revolut_pay', 'link'];
