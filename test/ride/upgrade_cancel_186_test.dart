import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';

/// v0.18.186 (contract.json#upgradeWhileSearching, #cancelScreens; owner
/// 2026-11-29 "Everything now"): the server's upgrade price, the "taking
/// long" sheet with its count-down, the optional reasons and the cancelled
/// state. Fails on main (none of these exist).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  final now = DateTime.utc(2026, 11, 29, 12);
  Map<String, dynamic> server({int left = 30}) => {
    'kind': 'category',
    'tripId': 'trp_1',
    'fromCategoryId': 'economy',
    'toCategoryId': 'priority',
    'upgradeQuoteId': 'qte_1',
    'fare': {'amountMinor': 33900, 'currency': 'SEK'},
    'difference': {'amountMinor': 8000, 'currency': 'SEK'},
    'etaMinutes': 4,
    'expiresAt': now.add(Duration(seconds: left)).toIso8601String(),
    'validitySeconds': 30,
  };

  testWidgets('reduced motion: the bolt does not move', (tester) async {
    await phone(tester);
    final q = UpgradeQuote.fromJson(server())!;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: UpgradeSearchCard(
              quote: q,
              categoryName: 'Priority',
              onSwitch: () {},
            ),
          ),
        ),
      ),
    );
    final pulse = tester.widget<ScaleTransition>(
      find.descendant(
        of: find.byKey(const ValueKey('upgrade-bolt')),
        matching: find.byType(ScaleTransition),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(pulse.scale.value, 1.0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'the quote is the server answer; add price; a broken answer is no offer',
    () {
      final q = UpgradeQuote.fromJson(server())!;
      expect(q.toCategoryId, 'priority');
      expect(q.fare, const Money(33900, 'SEK'));
      expect(q.difference, const Money(8000, 'SEK'));
      expect(q.secondsLeft(now), 30);
      expect(q.secondsLeft(now.add(const Duration(seconds: 31))), 0);
      final raise = UpgradeQuote.fromJson({
        'kind': 'raise',
        'tripId': 'trp_1',
        'fromCategoryId': 'premium',
      })!;
      expect(raise.isRaise, isTrue);
      expect(
        UpgradeQuote.fromJson({
          'kind': 'category',
          'fromCategoryId': 'economy',
        }),
        isNull,
      );
      expect(upgradeCategoryName('economy'), 'Movera');
    },
  );

  testWidgets('a slow phone: the bolt and the timer still pulse in step', (
    tester,
  ) async {
    await phone(tester);
    // 60 ms pass between building the bolt and the timer after it.
    var slept = false;
    debugOnRebuildDirtyWidget = (element, _) {
      if (!slept && element.widget is Icon) {
        slept = true;
        sleep(const Duration(milliseconds: 60));
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpgradeCountdownCard(
            quote: UpgradeQuote.fromJson(server())!,
            categoryName: 'Priority',
            clock: () => now,
            onSwitch: () {},
          ),
        ),
      ),
    );
    debugOnRebuildDirtyWidget = null;
    expect(slept, isTrue);
    double share(String key, double by) =>
        (tester
                .widget<ScaleTransition>(
                  find.descendant(
                    of: find.byKey(ValueKey(key)),
                    matching: find.byType(ScaleTransition),
                  ),
                )
                .scale
                .value -
            1) /
        by;
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        share('upgrade-timer', 0.12),
        closeTo(share('upgrade-bolt', 0.06), 0.001),
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'an icon that appears later joins the pulse, also on its way down',
    (tester) async {
      await phone(tester);
      Widget cards(int count) => MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (var i = 0; i < count; i++)
                UpgradeSearchCard(
                  quote: UpgradeQuote.fromJson(server())!,
                  categoryName: 'Priority',
                  onSwitch: () {},
                ),
            ],
          ),
        ),
      );
      double scale(int i) => tester
          .widget<ScaleTransition>(
            find.descendant(
              of: find.byKey(const ValueKey('upgrade-bolt')).at(i),
              matching: find.byType(ScaleTransition),
            ),
          )
          .scale
          .value;
      // The second icon appears in every part of the 1.6 s: up and down.
      for (var late = 100; late < 1600; late += 100) {
        await tester.pumpWidget(cards(1));
        await tester.pumpWidget(
          cards(2),
          duration: Duration(milliseconds: late),
        );
        final seen = <double>{};
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(scale(1), closeTo(scale(0), 0.0001), reason: '$late ms late');
          seen.add(scale(0));
        }
        expect(seen.length, greaterThan(4), reason: 'the icon moves');
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'taking long: the upgrade card over the optional reasons, on one page '
    '(decision 302; before, the offer had its own page first)',
    (tester) async {
      await phone(tester);
      final reason = ValueNotifier<String?>(null);
      var switched = false;
      var committed = false;
      final q = UpgradeQuote.fromJson(server())!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CancelRideSheet(
              takingLonger: true,
              reasonOut: reason,
              onConfirm: () async => committed = true,
              upgradeCard: UpgradeCountdownCard(
                quote: q,
                categoryName: 'Priority',
                clock: () => now,
                onSwitch: () => switched = true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Cancel ride?'), findsOneWidget);
      expect(find.textContaining('Switch to Priority for +80'), findsOneWidget);
      expect(find.text('Valid 0:30'), findsOneWidget);
      // Owner 2026-11-29: blue frame and bolt square (the app's pin blue).
      final card = tester.widget<Container>(
        find.byKey(const ValueKey('upgrade-countdown-card')),
      );
      expect(
        ((card.decoration! as BoxDecoration).border! as Border).top.color,
        upgradeBlue,
      );
      expect(upgradeBlue, const Color(0xFF1A73E8));
      final bolt = tester.widget<Container>(
        find
            .ancestor(
              of: find.byIcon(Icons.bolt_rounded),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((bolt.decoration! as BoxDecoration).color, upgradeBlue);
      // Owner 2026-11-29 "Byt also in blue".
      final byt = tester.widget<FilledButton>(
        find.byKey(const ValueKey('upgrade-switch')),
      );
      expect(byt.style!.backgroundColor!.resolve({}), upgradeBlue);
      // Owner 2026-11-29: a calm pulse on the bolt (1.0 -> 1.06 in 0.8 s, back).
      final pulse = tester.widget<ScaleTransition>(
        find.descendant(
          of: find.byKey(const ValueKey('upgrade-bolt')),
          matching: find.byType(ScaleTransition),
        ),
      );
      final first = pulse.scale.value;
      expect(first, inInclusiveRange(1.0, 1.06));
      await tester.pump(const Duration(milliseconds: 400));
      expect(pulse.scale.value, inInclusiveRange(1.0, 1.06));
      expect(pulse.scale.value, isNot(first));
      // The count-down timer icon pulses in step with the bolt.
      final timer = tester.widget<ScaleTransition>(
        find.descendant(
          of: find.byKey(const ValueKey('upgrade-timer')),
          matching: find.byType(ScaleTransition),
        ),
      );
      expect(
        (timer.scale.value - 1) / 0.12,
        closeTo((pulse.scale.value - 1) / 0.06, 0.02),
      );
      await tester.tap(find.byKey(const ValueKey('upgrade-switch')));
      expect(switched, isTrue);
      // Owner 2026-11-29 "Avboka red colors": the app's cancel red.
      final avboka = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('cancel-ride-confirm')),
          matching: find.byType(Text),
        ),
      );
      // Decision 303: the red of the approved picture.
      expect(avboka.style!.color, const Color(0xFFD93A2F));
      await tester.ensureVisible(
        find.byKey(const ValueKey('cancel-reason-wait_too_long')),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('cancel-reason-wait_too_long')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('cancel-ride-confirm')));
      await tester.pump();
      expect(reason.value, 'wait_too_long');
      expect(committed, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'driver on the way: one sheet, optional reasons, the server fee note',
    (tester) async {
      await phone(tester);
      CancelOutcome? outcome;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => outcome = await showCancelRideSheet(
                context,
                takingLonger: false,
                phase: CancelPhase.matched,
                feeNote: 'SERVER FEE LINE',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Driver or car'), findsOneWidget);
      expect(find.text('SERVER FEE LINE'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('cancel-reason-submit')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('cancel-reason-submit')));
      await tester.pumpAndSettle();
      expect(outcome?.cancelled, isTrue);
      expect(outcome?.reasonId, isNull);
    },
  );

  testWidgets(
    'confirm switch shows old, new and difference; cancelled offers Book again',
    (tester) async {
      await phone(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpgradeConfirmSheet(
              quote: UpgradeQuote.fromJson(server())!,
              fromName: 'Movera',
              toName: 'Priority',
              currentFare: const Money(25900, 'SEK'),
            ),
          ),
        ),
      );
      expect(find.text('Switch to Priority?'), findsOneWidget);
      expect(find.textContaining('+80'), findsOneWidget);
      expect(
        find.text('Pickup in about 4 min · Pay in the car'),
        findsOneWidget,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RideCancelledSheet(route: 'A → B', fee: 'No fee'),
          ),
        ),
      );
      expect(find.text('The ride is cancelled'), findsOneWidget);
      expect(find.text('Book again'), findsOneWidget);
    },
  );

  testWidgets(
    'owner 2026-11-30 "On avboka resan without time counting": no count-down on the cancel sheet card, Switch stays on',
    (tester) async {
      await phone(tester);
      var switched = false;
      final q = UpgradeQuote.fromJson(server(left: 0))!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpgradeCountdownCard(
              quote: q,
              categoryName: 'Priority',
              clock: () => now,
              showCountdown: false,
              onSwitch: () => switched = true,
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('upgrade-countdown')), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.byKey(const ValueKey('upgrade-switch')));
      expect(switched, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
