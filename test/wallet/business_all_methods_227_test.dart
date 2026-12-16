// Contract v0.18.227 step A BUSINESS-ALL-METHODS (owner 2026-12-15 option
// A): the Business profile pays with every method the zone offers, exactly
// as Personal, pay in car and the Movera balance included. The rider app
// never filtered methods by profile; these tests keep it that way (the
// Payments tab side of Wallet & Payments and the Choose a ride pay row).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';

/// The method tiles the Payments tab draws (`wallet-method-<id>` keys).
Set<String> _methodTiles(WidgetTester tester) => {
  for (final element
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('wallet-method-'),
          )
          .evaluate())
    (element.widget.key! as ValueKey<String>).value,
};

Future<Set<String>> _tilesFor(
  WidgetTester tester, {
  required bool business,
}) async {
  SharedPreferences.setMockInitialValues({RideProfileChoice.key: business});
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
  await tester.pumpAndSettle();
  expect(
    tester.getSemantics(find.text(business ? 'Business' : 'Personal')),
    isSemantics(isSelected: true, hasSelectedState: true),
  );
  return _methodTiles(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Payments tab: Business shows the same methods as Personal, '
      'pay in car included', (tester) async {
    final personal = await _tilesFor(tester, business: false);
    final business = await _tilesFor(tester, business: true);
    expect(personal, contains('wallet-method-cash'));
    expect(business, contains('wallet-method-cash'));
    expect(business, personal);
  });

  testWidgets('Choose a ride: the Business pay row offers Pay in car', (
    tester,
  ) async {
    final before = AppScope.instance.flags;
    AppScope.instance.flags = FeatureFlags.release;
    addTearDown(() => AppScope.instance.flags = before);
    SharedPreferences.setMockInitialValues({RideProfileChoice.key: true});

    await pumpV38(tester);
    await v38Frames(tester, 6);
    final profile = find.byKey(const ValueKey('select-ride-pay-profile'));
    expect(tester.widget<Text>(profile).data, 'Business');
    final name = find.byKey(const ValueKey('select-ride-pay-name'));
    expect(tester.widget<Text>(name).data, 'Pay in car');
    await v38Close(tester);
  });
}
