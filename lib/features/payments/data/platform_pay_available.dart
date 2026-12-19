import 'package:flutter_stripe/flutter_stripe.dart';

/// W3 (Fable): whether Apple Pay / Google Pay is set up on this phone, so
/// Choose a ride offers the row only then. Kept apart from the deferred
/// sheet (platform_pay_sheet.dart) so asking never loads it. Before Stripe
/// has its publishable key the phone cannot be asked: null (unknown).
Future<bool?> platformPayAvailable() async {
  try {
    if (Stripe.publishableKey.isEmpty) return null;
  } catch (_) {
    return null;
  }
  try {
    return await Stripe.instance.isPlatformPaySupported();
  } catch (_) {
    return false;
  }
}
