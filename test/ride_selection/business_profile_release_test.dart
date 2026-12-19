// Owner (decided): the Personal / Business switch is visible and working
// on Choose a ride, one value shared with Wallet & Payments, in every
// flavor, including the release-like ones TestFlight builds use.
//
// Payment screens D-7 (owner pictures 6a / 6b, deliberate update, Fable P2
// ruling): Choose a ride SHOWS the shared profile in the chip on the right of
// the pay row; it is switched on the Payment screen's "Paying as" card (D-2),
// not in the row. With the Business flag OFF there is no Business anywhere.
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

  testWidgets('release flags: Choose a ride shows the shared profile in the '
      'chip, and Wallet & Payments shows the same choice', (tester) async {
    final before = AppScope.instance.flags;
    AppScope.instance.flags = FeatureFlags.release;
    addTearDown(() => AppScope.instance.flags = before);

    await pumpV38(tester);
    expect(
      find.byKey(const ValueKey('ride-profile-chip-personal')),
      findsOneWidget,
    );
    await v38Close(tester);

    // The rider switches to Business (Paying as, D-2): Choose a ride's chip
    // and Wallet & Payments both read that one value.
    await tester.runAsync(() => RideProfileChoice.save(true));
    await pumpV38(tester);
    final chip = find.byKey(const ValueKey('ride-profile-chip-business'));
    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.text('Business')),
      findsOneWidget,
    );
    expect(await tester.runAsync(RideProfileChoice.load), isTrue);
    await v38Close(tester);

    // Wallet & Payments opens on the same choice.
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

  testWidgets('Business flag OFF: Choose a ride shows no Business at all '
      '(no chip, no word), even with Business saved', (tester) async {
    final before = AppScope.instance.flags;
    AppScope.instance.flags = FeatureFlags(enableBusinessProfile: false);
    addTearDown(() => AppScope.instance.flags = before);
    await tester.runAsync(() => RideProfileChoice.save(true));
    await pumpV38(tester);
    expect(
      find.byKey(const ValueKey('ride-profile-chip-business')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('ride-profile-chip-personal')),
      findsNothing,
    );
    expect(find.text('Business'), findsNothing);
    expect(find.byKey(const ValueKey('ride-profile-switch')), findsNothing);
    await v38Close(tester);
  });
}
