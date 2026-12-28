import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';

/// Bug 2026-11-30 (owner TestFlight screenshot, main 8a21517): the searching
/// "Cancel ride?" sheet with the upgrade card went under the status bar /
/// Dynamic Island. On an iPhone 15 (393x852, top safe area 59) the header
/// must sit below the safe area, the buttons stay on screen and the reasons
/// scroll inside the sheet. The card is the compact v3 look (plain bolt).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final now = DateTime.now().toUtc();
  UpgradeQuote quote() => UpgradeQuote.fromJson({
    'kind': 'category',
    'tripId': 'trp_1',
    'fromCategoryId': 'economy',
    'toCategoryId': 'priority',
    'upgradeQuoteId': 'qte_1',
    'fare': {'amountMinor': 33900, 'currency': 'SEK'},
    'difference': {'amountMinor': 8000, 'currency': 'SEK'},
    'etaMinutes': 4,
    'expiresAt': now.add(const Duration(minutes: 5)).toIso8601String(),
    'validitySeconds': 300,
  })!;

  testWidgets('cancel sheet stays below the iPhone safe area', (tester) async {
    // Fails on main: the header sat under the status bar (dy < 59).
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showCancelSearchSheet(
                  context,
                  takingLonger: false,
                  commit: () async => true,
                  feeNote: 'Cancelling now costs 35 kr',
                  onAdjustPickup: () {},
                  upgradeCard: UpgradeCountdownCard(
                    quote: quote(),
                    categoryName: 'Priority',
                    showCountdown: false,
                    onSwitch: () {},
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final title = find.text('Cancel ride?');
    expect(title, findsOneWidget);
    expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(59));
    // Decision 301: a grab line instead of the round x.
    final grab = find.byKey(const ValueKey('cancel-sheet-grab'));
    expect(tester.getTopLeft(grab).dy, greaterThanOrEqualTo(59));
    final sheet = find.byKey(const ValueKey('cancel-ride-sheet-body'));
    expect(tester.getTopLeft(sheet).dy, greaterThanOrEqualTo(59 + 16));
    for (final key in ['cancel-ride-keep', 'cancel-ride-confirm']) {
      expect(
        tester.getBottomLeft(find.byKey(ValueKey(key))).dy,
        lessThanOrEqualTo(852),
      );
    }
    expect(
      find.byKey(const ValueKey('cancel-ride-sheet-scroll')),
      findsOneWidget,
    );
    // v3 look: a plain bolt, no count-down.
    expect(find.byKey(const ValueKey('upgrade-bolt-plain')), findsOneWidget);
    expect(find.byKey(const ValueKey('upgrade-countdown')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
