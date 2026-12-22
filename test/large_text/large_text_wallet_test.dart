import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';
import 'large_text_screens.dart';

/// Large text, job C4 (2026-12-22): on the Wallet the two tabs ("Wallet",
/// "Payments") and every button seen while swiping through the Wallet tab
/// are whole at text 2.0 and 3.12, the title "Wallet & Payments" is whole
/// at 2.0 (two lines allowed), and every amount ("0,00 kr") stays on one
/// line at 2.0 and 3.12; at 1.0 the tabs and buttons are whole. On 320x568,
/// 375x667 and 390x844, in English, Swedish and French.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

/// "0,00 kr", "1 234,50 kr", "-12 kr": the number and its "kr".
final _amount = RegExp(r'-?\d[\d \u00A0]*(?:[.,]\d+)?[ \u00A0]kr');

/// Amounts on the screen that are not on one line, or end in "…".
List<String> _amountFaults(WidgetTester tester) {
  final faults = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize) continue;
    final text = box.text.toPlainText(includePlaceholders: false);
    for (final match in _amount.allMatches(text)) {
      if (match[0]!.contains(' ')) {
        faults.add('a space that can break in "${match[0]}" in "$text"');
      }
      if (box.didExceedMaxLines) {
        faults.add('dots "${match[0]}" in "$text"');
        continue;
      }
      final boxes = box.getBoxesForSelection(
        TextSelection(baseOffset: match.start, extentOffset: match.end),
      );
      final tops = boxes.map((b) => b.top.round()).toSet();
      if (tops.length > 1) faults.add('two lines "${match[0]}" in "$text"');
    }
  }
  return faults;
}

/// The buttons on the screen right now.
final _buttons = find.byWidgetPredicate(
  (w) => w is ButtonStyleButton && w.child is Text,
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = true);

  for (final text in textScales) {
    testWidgets('8-wallet: tabs and buttons whole, amounts on one line at '
        'text $text', (tester) async {
      final faults = <String>{};
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await largeTextScreens['8-wallet']!(
                tester,
                phone,
                text,
                language,
              );
              // Session A (18:55): from 1.6 the title may take two lines,
              // never cut. Checked at 2.0; at 3.12 single words are wider
              // than the line (REPORT-C, C4, rule 7).
              if (text == 2.0) {
                final title = find.text(L10n.current.walletAndPayments);
                for (final f in faultsIn(tester, title)) {
                  faults.add('$where title: $f');
                }
              }
              for (final tab in const ['wallet-tab-0', 'wallet-tab-1']) {
                final fault = controlFault(tester, _key(tab));
                if (fault != null) faults.add('$where $tab: $fault');
                for (final f in faultsIn(tester, _key(tab))) {
                  faults.add('$where $tab: $f');
                }
              }
              final size = phone.$1;
              for (var step = 0; step < 14; step++) {
                // The amount never breaks before "kr", at every size
                // (session A 21:05).
                for (final f in _amountFaults(tester)) {
                  faults.add('$where $f');
                }
                for (var i = 0; i < _buttons.evaluate().length; i++) {
                  for (final f in faultsIn(tester, _buttons.at(i))) {
                    if (f.kind != 'clipped') faults.add('$where button: $f');
                  }
                }
                await tester.dragFrom(
                  Offset(size.width / 2, size.height * 0.75),
                  const Offset(0, -120),
                );
                for (var frame = 0; frame < 5; frame++) {
                  await tester.pump(const Duration(milliseconds: 100));
                }
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
            await collectFlutterErrors(() => leaveScreen(tester));
            tester.takeException();
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
