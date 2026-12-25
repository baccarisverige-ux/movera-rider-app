import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/ride_selection/application/ride_profile_switcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'pay_row_d7_harness.dart';

/// Owner 2026-12-25: "when I click on business, I don't want to open all the
/// screen. I want to make animation also, nice animation to switch from
/// business to personal. And from personal to business."
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late List<bool> saved;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    saved = [];
    final oldSave = RideProfileChip.saveBusiness;
    RideProfileChip.saveBusiness = (business) async => saved.add(business);
    RideProfileSwitcher.debugMethodOf = (business) async =>
        business ? 'card:${payRowVisa.id}' : 'cash';
    addTearDown(() {
      RideProfileChip.saveBusiness = oldSave;
      RideProfileSwitcher.debugMethodOf = null;
    });
  });

  final chip = find.byType(RideProfileChip);
  final business = find.byKey(const ValueKey('ride-profile-chip-business'));
  final personal = find.byKey(const ValueKey('ride-profile-chip-personal'));
  String line(WidgetTester tester) =>
      tester.widget<Text>(payRowPart('name')).data!;

  testWidgets('a touch switches at once, no page; the method goes along', (
    tester,
  ) async {
    final selection = await pumpPayRow(tester, PayRowState.payInCar);
    expect(line(tester), 'Pay in car');
    await tester.tap(chip);
    await tester.pump();
    // The first frame after the touch.
    expect(business, findsOneWidget);
    expect(line(tester), 'Visa •••• 4242');
    expect(selection.selectedPaymentItem()!.brand, 'card:${payRowVisa.id}');
    expect(saved, [true]);
    await v38Frames(tester, 10);
    expect(find.byType(PaymentScreenPage), findsNothing);
    await tester.tap(chip);
    await tester.pump();
    expect(personal, findsOneWidget);
    expect(line(tester), 'Pay in car');
    expect(saved, [true, false]);
    await v38Close(tester);
  });

  testWidgets('the payment method at the left still opens the page', (
    tester,
  ) async {
    await pumpPayRow(tester, PayRowState.payInCar);
    await tester.tap(payRowPart('name'));
    await v38Frames(tester, 10);
    expect(find.byType(PaymentScreenPage), findsOneWidget);
    expect(saved, isEmpty);
    await v38Close(tester);
  });

  testWidgets('the film: both words move for 0.45 s, the width follows', (
    tester,
  ) async {
    await pumpPayRow(tester, PayRowState.payInCar);
    final words = [
      for (final word in ['Personal', 'Business'])
        find.descendant(of: chip, matching: find.text(word)),
    ];
    final before = tester.getSize(personal).width;
    await tester.tap(chip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(words[0], findsOneWidget);
    expect(words[1], findsOneWidget);
    // Never a "…" that comes and goes while the width follows.
    for (final word in words) {
      expect(tester.widget<Text>(word).overflow, TextOverflow.clip);
    }
    // The old one goes up, the new one comes from below.
    expect(
      tester.getCenter(words[0]).dy,
      lessThan(tester.getCenter(words[1]).dy),
    );
    final during = tester.getSize(business).width;
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(words[0], findsNothing);
    expect(words[1], findsOneWidget);
    final after = tester.getSize(business).width;
    expect(
      during,
      inInclusiveRange(
        before < after ? before : after,
        before < after ? after : before,
      ),
    );
    expect(tester.takeException(), isNull);
    await v38Close(tester);
  });

  testWidgets('a touch while it moves turns back, without a jump', (
    tester,
  ) async {
    await pumpPayRow(tester, PayRowState.payInCar);
    await tester.tap(chip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final at = tester.getSize(business).width;
    await tester.tap(chip);
    await tester.pump();
    expect(tester.getSize(personal).width, closeTo(at, 1));
    await tester.pump(const Duration(milliseconds: 460));
    await tester.pump();
    expect(find.text('Business'), findsNothing);
    expect(line(tester), 'Pay in car');
    expect(saved, [true, false]);
    await v38Close(tester);
  });

  testWidgets('reduce motion: changes without movement', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpPayRow(tester, PayRowState.payInCar);
    await tester.tap(chip);
    await tester.pump();
    expect(
      find.descendant(of: chip, matching: find.text('Personal')),
      findsNothing,
    );
    expect(
      find.descendant(of: chip, matching: find.text('Business')),
      findsOneWidget,
    );
    await v38Close(tester);
  });

  testWidgets('one light vibration for a touch', (tester) async {
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpPayRow(tester, PayRowState.payInCar);
    await tester.tap(chip);
    await v38Frames(tester, 10);
    expect(felt, ['HapticFeedbackType.lightImpact']);
    await v38Close(tester);
  });

  testWidgets("the other method is not known yet: a ring, then both", (
    tester,
  ) async {
    final read = Completer<String?>();
    RideProfileSwitcher.debugMethodOf = (_) => read.future;
    await pumpPayRow(tester, PayRowState.payInCar);
    await tester.tap(chip);
    await tester.pump();
    expect(personal, findsOneWidget);
    expect(line(tester), 'Pay in car');
    expect(
      find.byKey(const ValueKey('ride-profile-chip-waiting')),
      findsOneWidget,
    );
    read.complete('card:${payRowVisa.id}');
    await tester.pump();
    await tester.pump();
    expect(business, findsOneWidget);
    expect(line(tester), 'Visa •••• 4242');
    await v38Close(tester);
  });

  testWidgets('a screen reader: one button that switches', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPayRow(tester, PayRowState.payInCar);
    final data = tester.getSemantics(chip).getSemanticsData();
    expect(data.label, 'Switch to Business');
    expect(data.value, 'Personal');
    handle.dispose();
    await v38Close(tester);
  });
}
