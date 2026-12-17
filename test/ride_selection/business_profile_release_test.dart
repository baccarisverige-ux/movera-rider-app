// Owner (decided): the Personal / Business switch is visible and working
// on Choose a ride, one value shared with Wallet & Payments, in every
// flavor, including the release-like ones TestFlight builds use.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('the Business profile is on in every flavor', () {
    for (final flavor in AppFlavor.values) {
      final env = AppEnv(flavor: flavor, apiBaseUrl: 'https://api.test');
      expect(
        FeatureFlags.forEnvironment(env).businessProfile,
        isTrue,
        reason: flavor.name,
      );
    }
  });

  testWidgets('release flags: Choose a ride shows Personal and Business, '
      'Business switches, and Wallet & Payments shows the same choice', (
    tester,
  ) async {
    final before = AppScope.instance.flags;
    AppScope.instance.flags = FeatureFlags.release;
    addTearDown(() => AppScope.instance.flags = before);

    await pumpV38(tester);
    final business = find.byKey(const ValueKey('ride-profile-business'));
    expect(business, findsOneWidget);
    expect(find.byKey(const ValueKey('ride-profile-personal')), findsOneWidget);
    final profile = find.byKey(const ValueKey('select-ride-pay-profile'));
    expect((tester.widget<Text>(profile)).data, 'Personal');

    await tester.tap(business);
    await v38Frames(tester, 6);
    expect((tester.widget<Text>(profile)).data, 'Business');
    expect(await tester.runAsync(RideProfileChoice.load), isTrue);
    await v38Close(tester);

    // Wallet & Payments opens on the choice made on Choose a ride.
    await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
    await tester.pumpAndSettle();
    // Payment screens D-2 (picture 1i): the Paying-as card says Business.
    expect(
      find.byKey(const ValueKey('paying-as-business')),
      findsOneWidget,
      reason: 'Business is the selected profile in Wallet & Payments',
    );
    expect(find.byKey(const ValueKey('paying-as-personal')), findsNothing);
  });
}
