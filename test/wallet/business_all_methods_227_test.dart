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
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';

/// The method tiles the Payments tab draws, as method ids: `wallet-method-<id>`
/// (before the payment screens D-2) or `payment-row-<brand>` (D-2's body;
/// `payment-row-selected` is the tick, not a row).
Set<String> _methodTiles(WidgetTester tester) => {
  for (final element in find.byWidgetPredicate((w) {
    if (w.key is! ValueKey<String>) return false;
    final key = (w.key! as ValueKey<String>).value;
    return key.startsWith('wallet-method-') ||
        (key.startsWith('payment-row-') && key != 'payment-row-selected');
  }).evaluate())
    (element.widget.key! as ValueKey<String>).value
        .replaceFirst('wallet-method-', '')
        .replaceFirst('payment-row-', ''),
};

Future<Set<String>> _tilesFor(
  WidgetTester tester, {
  required bool business,
}) async {
  SharedPreferences.setMockInitialValues({RideProfileChoice.key: business});
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(const MaterialApp(home: WalletScreen()));
  await tester.pumpAndSettle();
  // D-2 shows the profile on the "Paying as" card; before it, a selected tab.
  final payingAs = find.byKey(
    ValueKey(business ? 'paying-as-business' : 'paying-as-personal'),
  );
  if (payingAs.evaluate().isEmpty) {
    expect(
      tester.getSemantics(find.text(business ? 'Business' : 'Personal')),
      isSemantics(isSelected: true, hasSelectedState: true),
    );
  } else {
    expect(payingAs, findsOneWidget);
  }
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
    expect(personal, contains('cash'));
    expect(business, contains('cash'));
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
    // Before the payment screens D-7 the profile is a text on the pay row;
    // D-7's row shows it in the Personal / Business chip.
    final profile = find.byKey(const ValueKey('select-ride-pay-profile'));
    if (profile.evaluate().isNotEmpty) {
      expect(tester.widget<Text>(profile).data, 'Business');
    } else {
      expect(
        find.descendant(
          of: find.byType(RideProfileChip),
          matching: find.text('Business'),
        ),
        findsOneWidget,
      );
    }
    final name = find.byKey(const ValueKey('select-ride-pay-name'));
    expect(tester.widget<Text>(name).data, 'Pay in car');
    await v38Close(tester);
  });
}
