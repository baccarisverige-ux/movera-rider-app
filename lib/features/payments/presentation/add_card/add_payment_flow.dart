import 'package:flutter/widgets.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_flow_pages.dart'
    deferred as add_pages;

/// Payment screens D-3: "+ Add payment method" of both hosts. The Add pages
/// and Stripe's card call load the first time it is tapped (owner LT-4
/// "load on open": they stay out of the first web download). True when a
/// card was added or removed (the host reads its list again).
Future<bool> openAppAddPaymentMethod(BuildContext context) async {
  await add_pages.loadLibrary();
  if (!context.mounted) return false;
  return add_pages.openAddPaymentMethodNow(context);
}
