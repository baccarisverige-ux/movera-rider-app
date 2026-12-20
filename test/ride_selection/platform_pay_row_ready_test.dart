import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';

/// W3 (Fable): Apple Pay (iPhone) / Google Pay (Android) are offered only
/// while the phone's wallet is set up (PlatformPaySheet.available()).
void main() {
  for (final (platform, brand) in [
    (TargetPlatform.iOS, 'apple'),
    (TargetPlatform.android, 'google_pay'),
  ]) {
    test('${platform.name}: $brand shown when ready, hidden when not', () {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final s = RideSelectionController()
          ..setZonePaymentMethods(ZoneDefaults.paymentMethods);
        // Fable M2: hidden until the zone key came and the phone said yes.
        expect(s.payments().map((p) => p.brand), isNot(contains(brand)));
        s.setPlatformPayReady(true);
        expect(s.payments().map((p) => p.brand), contains(brand));
        s.selectPaymentByBrand(brand);
        s.setPlatformPayReady(false);
        expect(s.payments().map((p) => p.brand), isNot(contains(brand)));
        expect(s.selectedPaymentItem()?.brand, 'cash');
        s.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
