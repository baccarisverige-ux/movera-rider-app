import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

/// The "Add money for faster pickup" box (owner 2026-12-22), closed and
/// open, at 320, 390 and 402 wide, text 1.0 to 3.12, in English, Swedish and
/// French: no word is parted and every button shows its amount whole. (Job
/// C5 pinned the price in this row, "154,00 kr"; the price is gone from it.)
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final width in const [320.0, 390.0, 402.0]) {
    for (final text in const [1.0, 1.6, 2.0, 3.12]) {
      testWidgets('$width wide, text $text: words and buttons whole', (
        tester,
      ) async {
        final faults = <String>[];
        for (final language in const ['en', 'sv', 'fr']) {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = Size(width, 900);
          addTearDown(tester.view.reset);
          L10n.use(language);
          addTearDown(() => L10n.use('en'));
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(language),
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(text)),
                child: child!,
              ),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: RaiseBidRow(
                    steps: const [50, 100, 150],
                    stepLabel: (step) => '+$step,00 kr',
                    onRaise: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byKey(const ValueKey('raise-bid-toggle')));
          await tester.pumpAndSettle();
          final error = tester.takeException();
          if (error != null) faults.add('$language: $error');
          for (final e
              in find
                  .descendant(
                    of: find.byType(RaiseBidRow),
                    matching: find.byType(RichText),
                  )
                  .evaluate()) {
            final line = e.renderObject! as RenderParagraph;
            final words = line.text.toPlainText();
            final lines = {
              for (final word in RegExp(r'\S+').allMatches(words))
                word[0]!: line
                    .getBoxesForSelection(
                      TextSelection(
                        baseOffset: word.start,
                        extentOffset: word.end,
                      ),
                    )
                    .map((b) => b.top.round())
                    .toSet()
                    .length,
            };
            if (lines.values.any((n) => n > 1)) {
              faults.add('$language: "$words" parts a word');
            }
          }
          for (final step in const [50, 100, 150]) {
            final chip = tester.getRect(
              find.byKey(ValueKey('raise-bid-step-$step')),
            );
            final label = find.text('+$step,00 kr');
            final shown = tester.getRect(label);
            // Not cut, and as large as the rider's text size asks.
            if (shown.left < chip.left + 2 ||
                shown.right > chip.right - 2 ||
                shown.height < tester.getSize(label).height - 0.5) {
              faults.add('$language: +$step is $shown in $chip');
            }
          }
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }
}
