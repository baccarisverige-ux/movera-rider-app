import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/menu_robot.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'harness/iphone_interceptor.dart';

/// The looping panel animations stay still in tests so `pumpAndSettle`
/// settles; their own tests switch them on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SlotMotion.enabled = false;
  MenuRobot.moves = false;
  // No map service answers in widget tests (see TopBarAddressLookup).
  TopBarAddressLookup.enabled = false;
  // Owner 2026-12-10: Home opens at the LOW stop. The Home tests written for
  // the down stop (its layout, goldens and the one-stop drags from it) still
  // open there; test/home_low_stop/home_opens_at_low_test.dart switches the
  // new opening on and pins it.
  Home.opensAtLow = false;
  // The promotion tab opens by itself once per promotion and app run: each
  // test starts as a fresh run.
  setUp(PromoTab.autoOpened.clear);
  // Job C9: so is the Payments tab's memory of this app run.
  setUp(forgetAppPaymentScreenMemory);
  // The iPhone's own wrapper, so that its sizes and touches are what is
  // tested (the web's is built the same way).
  setUp(() {
    PointerInterceptorPlatform.instance = IPhonePointerInterceptor();
    IPhoneSizes.clear();
  });
  tearDown(() {
    final smaller = IPhoneSizes.smaller.toSet().toList();
    IPhoneSizes.clear();
    expect(smaller, isEmpty, reason: 'smaller on the iPhone than on Android');
  });
  await testMain();
}
